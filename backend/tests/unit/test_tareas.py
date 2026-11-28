"""Tareas programadas (contrato §6.12) con una conexión falsa que anota cada CALL."""

import json
from datetime import UTC, date, datetime
from typing import Any

import pytest

from kaizen.tareas.__main__ import ConfiguracionTareas, main
from kaizen.tareas.tareas import TAREAS, particiones

HOY = date(2026, 11, 30)


class Cursor:
    def __init__(self, fila: tuple[Any, ...] | None) -> None:
        self._fila = fila

    def fetchone(self) -> tuple[Any, ...] | None:
        return self._fila


class ConexionFalsa:
    """Responde a cada procedimiento con lo que regresaría la base; puede fallar a propósito."""

    def __init__(
        self, respuestas: dict[str, tuple[Any, ...]] | None = None, falla: bool = False
    ) -> None:
        self.ejecutadas: list[tuple[str, Any]] = []
        self.respuestas = respuestas or {}
        self.falla = falla
        self.transacciones = 0
        self.cerrada = False

    def execute(self, sql: str, params: Any = ()) -> Cursor:
        if self.falla and sql.startswith("CALL"):
            raise RuntimeError("la base no responde")
        self.ejecutadas.append((sql, params))
        nombre = next((n for n in self.respuestas if n in sql), None)
        return Cursor(self.respuestas.get(nombre) if nombre else None)

    def transaction(self) -> "ConexionFalsa":
        self.transacciones += 1
        return self

    def __enter__(self) -> "ConexionFalsa":
        return self

    def __exit__(self, *_: object) -> None:
        self.cerrada = True


RESPUESTAS = {
    "sp_generar_sugerencias": (12,),
    "sp_limpiar_expirados": (3, 1),
    "sp_otorgar_logros_semanales": (5,),
    "sp_reconstruir_rachas": (0,),
}


def correr(
    tarea: str, conn: ConexionFalsa, capsys: pytest.CaptureFixture[str]
) -> tuple[int, dict[str, Any]]:
    codigo = main(
        [tarea], conectar=lambda: conn, ahora=lambda: datetime(2026, 11, 30, 8, 0, tzinfo=UTC)
    )
    salida = [x for x in capsys.readouterr().out.splitlines() if x.startswith("{")]
    return codigo, json.loads(salida[-1])


@pytest.mark.parametrize(
    ("tarea", "llamada", "esperado"),
    [
        ("escalera", "CALL sp_generar_sugerencias(NULL, %s, NULL)", {"sugerencias_creadas": 12}),
        (
            "limpieza",
            "CALL sp_limpiar_expirados(NULL, NULL)",
            {"sesiones_borradas": 3, "tokens_borrados": 1},
        ),
        ("logros", "CALL sp_otorgar_logros_semanales(%s, NULL)", {"logros_otorgados": 5}),
        ("verificar-rachas", "CALL sp_reconstruir_rachas(NULL, NULL)", {"rachas_corregidas": 0}),
    ],
)
def test_cada_tarea_llama_su_procedimiento(
    tarea: str, llamada: str, esperado: dict[str, int], capsys: pytest.CaptureFixture[str]
) -> None:
    conn = ConexionFalsa(RESPUESTAS)
    codigo, linea = correr(tarea, conn, capsys)
    assert codigo == 0
    assert linea == {"tarea": tarea, "fecha": "2026-11-30", "ok": True, **esperado}
    sqls = [s for s, _ in conn.ejecutadas]
    assert sqls[0] == "SELECT set_config('TimeZone', 'UTC', false)", "las tareas trabajan en UTC"
    assert llamada in sqls
    assert conn.transacciones == 1 and conn.cerrada, "en su propia transacción y cierra la conexión"
    if "%s" in llamada:
        assert (llamada, (HOY,)) in conn.ejecutadas, "con la fecha UTC de hoy"


def test_verificar_rachas_con_diferencias_avisa_y_sale_con_1(
    capsys: pytest.CaptureFixture[str],
) -> None:
    codigo, linea = correr(
        "verificar-rachas", ConexionFalsa({"sp_reconstruir_rachas": (4,)}), capsys
    )
    assert codigo == 1
    assert linea["ok"] is False and linea["rachas_corregidas"] == 4 and "triggers" in linea["aviso"]


def test_particiones_de_los_dos_meses_siguientes_cruzando_el_anio() -> None:
    conn = ConexionFalsa()
    assert particiones(conn, date(2026, 11, 25)).datos == {"meses": ["2026-12", "2027-01"]}
    assert particiones(conn, date(2026, 12, 25)).datos == {"meses": ["2027-01", "2027-02"]}
    assert [p for _, p in conn.ejecutadas] == [
        (date(2026, 12, 1),),
        (date(2027, 1, 1),),
        (date(2027, 1, 1),),
        (date(2027, 2, 1),),
    ]


def test_una_falla_de_la_base_sale_con_1_sin_detalles(capsys: pytest.CaptureFixture[str]) -> None:
    codigo, linea = correr("escalera", ConexionFalsa(falla=True), capsys)
    assert codigo == 1
    assert linea == {"tarea": "escalera", "ok": False, "error": "RuntimeError"}


def test_tarea_desconocida_y_lista_completa() -> None:
    with pytest.raises(SystemExit):
        main(["inventada"], conectar=ConexionFalsa)
    assert sorted(TAREAS) == ["escalera", "limpieza", "logros", "particiones", "verificar-rachas"]


def test_configuracion_desde_el_entorno(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("KAIZEN_TAREAS_DB_PASSWORD", "secreta")
    monkeypatch.setenv(
        "KAIZEN_TAREAS_DB_CONNINFO", "host=10.10.0.1 dbname=kaizen user=kaizen_tareas"
    )
    cfg = ConfiguracionTareas()  # type: ignore[call-arg]
    assert cfg.tareas_db_conninfo.endswith("user=kaizen_tareas")
    assert "secreta" not in repr(cfg), "la contraseña no se imprime"
