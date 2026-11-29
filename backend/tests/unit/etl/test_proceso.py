"""El ETL completo sobre el mundo de `conftest.py`, con MongoDB en memoria.

Cubre documentos, Laboratorio (verdad conocida), indicadores, k ≥ 5, sin datos personales,
idempotencia, cancelación de cuentas y gráficas.
"""

import json
import re
from datetime import UTC, date, datetime, timedelta
from pathlib import Path

import pandas as pd
import pytest
from memoria import BaseMemoria, ColeccionMemoria

from conftest import HOY, uid
from kaizen.etl.carga import LOTE, CargadorMongo
from kaizen.etl.configuracion import ConfiguracionEtl
from kaizen.etl.extraccion import CONSULTAS, DatosOrigen
from kaizen.etl.laboratorio import franja, semana_iso, zona
from kaizen.etl.proceso import ProcesoEtl, con_reintentos, registrar_fallo
from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac
from kaizen.reportes.graficas import GRAFICAS, generar_todas

LLAVE = "22" * 32
AHORA = datetime(2026, 11, 25, 18, 0, tzinfo=UTC)
UUID = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")


def correr(
    origen: DatosOrigen,
    base: BaseMemoria,
    salidas: Path,
    previo: dict | None = None,
    ahora: datetime = AHORA,
) -> dict:
    return ProcesoEtl(
        lambda: origen, base, LLAVE, salidas, HOY, ahora, control_previo=previo
    ).correr()


def sdn(n: int) -> str:
    from uuid import UUID as U

    return GeneradorHmac(LLAVE).usuario(U(uid(n)))


def test_corrida_completa_escribe_todo(origen: DatosOrigen, tmp_path: Path) -> None:
    base = BaseMemoria()
    etl = correr(origen, base, tmp_path)
    assert etl["completa"] is True
    assert etl["escritos"]["resumen_diario"] == 6 * 70
    assert etl["escritos"]["indicadores"] == 8
    assert etl["escritos"]["referencias"] == 2
    assert set(etl["etapas"]) == {
        "extraer",
        "limpiar",
        "transformar",
        "cargar",
        "laboratorio",
        "indicadores",
        "graficas",
    }
    assert sorted(etl["graficas"]) == [f"I{i}.png" for i in range(1, 9)]
    assert all((tmp_path / "reportes" / f"I{i}.png").stat().st_size > 10_000 for i in range(1, 9))
    calidad = json.loads((tmp_path / "calidad" / "ultima_corrida.json").read_text())
    assert calidad["duracion_s"] >= 0
    control = base["etl_control"].uno(_id="marca")
    assert control["estado"] == "ok" and control["ultima_completa"] == AHORA
    panel = base["panel_admin"].uno(_id="actual")
    assert [i["codigo"] for i in panel["indicadores"]] == [f"I{i}" for i in range(1, 9)]
    assert all("_id" not in i for i in panel["indicadores"])
    assert panel["proxima_corrida"] == AHORA + timedelta(hours=3)
    assert panel["resumen"]["usuarios_registrados"] == 6
    assert panel["datos_sinteticos"] is True


def test_resumen_diario_y_seudonimos(origen: DatosOrigen, tmp_path: Path) -> None:
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    doc = base["resumen_diario"].uno(usuario_sdn=sdn(0), fecha=datetime(2026, 11, 24, tzinfo=UTC))
    assert doc["region"] == "MX-NORTE"
    assert doc["programados"] == 2  # martes: Ejercicio y Lectura (L–V)
    assert doc["senal"] == {"animo": 3, "energia": 5 if doc["habitos"][0]["cumplido"] else 3}
    ej = next(h for h in doc["habitos"] if h["categoria_clave"] == "ejercicio")
    assert ej["subcategoria_clave"] == "aerobico_moderado" and ej["zona_evidencia"] == "optimo"
    assert ej["capsula"] == {"activa": True, "racha_objetivo": 7, "abierta": False}
    assert ej["volumen_base"] in (None, 30.0) and ej["nivel"] == 2
    domingo = base["resumen_diario"].uno(
        usuario_sdn=sdn(0), fecha=datetime(2026, 11, 22, tzinfo=UTC)
    )
    assert domingo["programados"] == 1, "la lectura es de lunes a viernes"
    logro = base["resumen_diario"].uno(usuario_sdn=sdn(3), fecha=datetime(2026, 9, 25, tzinfo=UTC))
    assert logro["logros_nuevos"] == ["racha_7"]


def test_ningun_documento_lleva_datos_personales(origen: DatosOrigen, tmp_path: Path) -> None:
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    for nombre, coleccion in base.colecciones.items():
        texto = json.dumps(coleccion.todos(), default=str)
        assert not UUID.search(texto), f"{nombre} tiene un UUID"
        assert "nombre" not in texto and "email" not in texto


def test_k_anonimato_en_metricas_e_indicadores(origen: DatosOrigen, tmp_path: Path) -> None:
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    # 2 usuarios por región: ninguna categoría por región llega a 5
    assert all(d["por_categoria"] == {} for d in base["metricas_globales"].todos())
    i3 = base["indicadores"].uno(_id="I3")
    assert i3["series"] == [], "las regiones tienen 2 usuarios cada una"
    resumen = base["panel_admin"].uno(_id="actual")["resumen"]
    assert all(r["usuarios_activos"] is None for r in resumen["por_region"])


def test_indicadores_con_su_forma(origen: DatosOrigen, tmp_path: Path) -> None:
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    ind = {d["_id"]: d for d in base["indicadores"].todos()}
    assert ind["I1"]["grafica"] == "lineas" and len(ind["I1"]["series"]) == 69
    assert {"etiqueta", "valor", "semanal", "n"} <= set(ind["I1"]["series"][0])
    i2 = {s["etiqueta"]: s for s in ind["I2"]["series"]}
    assert i2["Ejercicio"]["mediana"] == 2 and i2["Ejercicio"]["n"] == 6
    (escalera,) = ind["I4"]["series"]
    assert escalera["etiqueta"] == "Subir · constancia alta" and escalera["n"] == 6
    assert escalera["antes"] is not None and escalera["despues"] is not None
    assert ind["I4"]["nota"] is None
    i5 = {(s["etiqueta"], s["variable"]): s for s in ind["I5"]["series"]}
    assert ("Ejercicio", "energia") in i5 and i5[("Ejercicio", "energia")]["n"] == 5
    assert [s["etiqueta"] for s in ind["I6"]["series"]] == ["30 días", "60 días", "90 días"]
    assert ind["I6"]["series"][0]["con_capsula"] == 100.0
    i7 = {s["etiqueta"]: s for s in ind["I7"]["series"]}
    assert i7["Aeróbico moderado"]["optimo"] == 6 and i7["Lectura"]["bajo"] == 6
    assert [s["etiqueta"] for s in ind["I8"]["series"]] == ["Con logros"]
    assert "se necesitan 5" in ind["I8"]["nota"]


def test_i4_sin_14_dias_despues_explica_por_que(origen: DatosOrigen, tmp_path: Path) -> None:
    origen.sugerencias["resuelta"] = HOY - timedelta(days=2)
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    i4 = base["indicadores"].uno(_id="I4")
    assert i4["series"] == [] and "6 ajustes aceptados" in i4["nota"]


def test_laboratorio_encuentra_el_efecto_plantado_y_ninguno_falso(
    origen: DatosOrigen, tmp_path: Path
) -> None:
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    semana = semana_iso(HOY - timedelta(days=7))
    dani = base["perspectivas_semanales"].uno(usuario_sdn=sdn(0), semana=semana)
    assert dani["datos_suficientes"] is True
    asociaciones = [p for p in dani["perspectivas"] if p["tipo"] == "asociacion"]
    assert len(asociaciones) == 1
    (a,) = asociaciones
    assert (a["categoria"], a["variable"], a["delta"]) == ("Ejercicio", "energia", 2.0)
    assert a["dias_con"] >= 7 and a["dias_sin"] >= 7
    otro = base["perspectivas_semanales"].uno(usuario_sdn=sdn(1), semana=semana)
    assert not [p for p in otro["perspectivas"] if p["tipo"] == "asociacion"], (
        "señal plana: sin asociación"
    )
    assert base["perspectivas_semanales"].uno(usuario_sdn=sdn(5)) is None, (
        "sin señales no hay Laboratorio"
    )
    rangos = {
        p["subcategoria_clave"]: p for p in dani["perspectivas"] if p["tipo"] == "rango_evidencia"
    }
    assert rangos["lectura"]["zona"] == "bajo" and rangos["lectura"]["cita"] == "Bavishi 2016"
    assert rangos["aerobico_moderado"]["periodo"] == "semana"
    franjas = [p for p in dani["perspectivas"] if p["tipo"] == "franja_horaria"]
    assert all(p["franja"] in {"manana", "tarde", "noche"} for p in franjas)


def test_laboratorio_datos_insuficientes_y_capsula_cercana(
    origen: DatosOrigen, tmp_path: Path
) -> None:
    # Solo 10 días de señales: insuficientes en todas las semanas
    origen.senales = origen.senales[origen.senales["fecha"] > HOY - timedelta(days=10)]
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    docs = base["perspectivas_semanales"].todos()
    assert docs and all(not d["datos_suficientes"] and d["perspectivas"] == [] for d in docs)


def test_habito_formado_y_capsula_cercana(origen: DatosOrigen, tmp_path: Path) -> None:
    # Ejercicio cumplido todos los días: llega a 66 en la semana del 16-nov
    origen.registros.loc[origen.registros["habito_id"] == uid(100), "cumplido"] = True
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    docs = {
        d["semana"]: d for d in base["perspectivas_semanales"].todos() if d["usuario_sdn"] == sdn(0)
    }
    formados = [
        s for s, d in docs.items() for p in d["perspectivas"] if p["tipo"] == "habito_formado"
    ]
    assert formados == ["2026-W47"]
    # Hoy lleva 70 días seguidos: una cápsula de 72 está a 2 días
    origen.capsulas.loc[0, "racha_objetivo"] = 72
    base2 = BaseMemoria()
    correr(origen, base2, tmp_path)
    actual = base2["perspectivas_semanales"].uno(usuario_sdn=sdn(0), semana=semana_iso(HOY))
    assert [
        p["dias_restantes"] for p in actual["perspectivas"] if p["tipo"] == "capsula_cercana"
    ] == [2]


def test_idempotente_e_incremental(origen: DatosOrigen, tmp_path: Path) -> None:
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    foto = {
        k: json.dumps(c.todos(), default=str, sort_keys=True) for k, c in base.colecciones.items()
    }
    previo = base["etl_control"].uno(_id="marca")
    etl = correr(origen, base, tmp_path, previo)
    assert etl["completa"] is False, "la completa es una vez al día"
    assert etl["escritos"]["resumen_diario"] == 6 * 4, "solo los últimos 3 días y hoy"
    for nombre in ("resumen_diario", "perspectivas_semanales", "metricas_globales", "indicadores"):
        assert json.dumps(base[nombre].todos(), default=str, sort_keys=True) == foto[nombre], nombre
    al_dia_siguiente = correr(origen, base, tmp_path, previo, AHORA + timedelta(hours=25))
    assert al_dia_siguiente["completa"] is True


def test_cancelar_cuenta_borra_su_analitica(origen: DatosOrigen, tmp_path: Path) -> None:
    base = BaseMemoria()
    correr(origen, base, tmp_path)
    assert base["resumen_diario"].uno(usuario_sdn=sdn(4)) is not None
    origen.usuarios = origen.usuarios[origen.usuarios["usuario_id"] != uid(4)]
    for tabla in ("habitos", "registros", "senales"):
        df = getattr(origen, tabla)
        setattr(origen, tabla, df[df["usuario_id"] != uid(4)])
    etl = correr(origen, base, tmp_path)
    assert etl["escritos"]["cuentas_canceladas_borradas"] > 0
    assert base["resumen_diario"].uno(usuario_sdn=sdn(4)) is None
    assert base["perspectivas_semanales"].uno(usuario_sdn=sdn(4)) is None


def test_un_fallo_queda_en_etl_control_y_la_siguiente_es_completa(tmp_path: Path) -> None:
    base = BaseMemoria()
    base["etl_control"].bulk_write([])
    registrar_fallo(base, AHORA, RuntimeError("se cayó la réplica"))
    control = base["etl_control"].uno(_id="marca")
    assert control["estado"] == "fallo" and "se cayó la réplica" in control["error"]
    proceso = ProcesoEtl(lambda: None, base, LLAVE, tmp_path, HOY, AHORA, control_previo=control)  # type: ignore[arg-type,return-value]
    assert proceso.es_completa()


def test_con_reintentos() -> None:
    intentos = []

    def falla_dos_veces() -> str:
        intentos.append(1)
        if len(intentos) < 3:
            raise ConnectionError
        return "listo"

    assert con_reintentos(falla_dos_veces, "prueba", (ConnectionError,), pausa=0) == "listo"
    with pytest.raises(ConnectionError):
        con_reintentos(
            lambda: (_ for _ in ()).throw(ConnectionError()), "prueba", (ConnectionError,), 2, 0
        )


def test_cargador_en_lotes() -> None:
    base = BaseMemoria()
    docs = [{"_id": f"d{i}", "v": i} for i in range(LOTE + 5)]
    assert CargadorMongo(base).guardar("indicadores", docs) == LOTE + 5
    assert base["indicadores"].llamadas == 2
    assert isinstance(base["indicadores"], ColeccionMemoria)


def test_zona_y_franja() -> None:
    assert zona(100, "aumentar", 150, 300, 600) == "bajo"
    assert zona(200, "aumentar", 150, 300, 600) == "optimo"
    assert zona(400, "aumentar", 150, 300, 600) == "alto"
    assert zona(700, "aumentar", 150, 300, 600) == "excesivo"
    assert zona(400, "aumentar", 150, 300, None) == "alto"
    assert zona(1, "reducir", 0, 2, 6) == "optimo"
    assert zona(4, "reducir", 0, 2, 6) == "alto"
    assert zona(8, "reducir", 0, 2, 6) == "excesivo"
    assert zona(5, "aumentar", None, None, None) == "sin_referencia"
    assert [franja(h) for h in (5, 11, 12, 18, 19, 4)] == [
        "manana",
        "manana",
        "tarde",
        "tarde",
        "noche",
        "noche",
    ]


def test_graficas_vacias_y_con_nota(tmp_path: Path) -> None:
    for tipo in GRAFICAS:
        ind = {
            "codigo": f"X_{tipo}",
            "titulo": "t",
            "grafica": tipo,
            "series": [],
            "nota": "falta tiempo",
            "periodo": {"desde": date(2026, 11, 1), "hasta": date(2026, 11, 2)},
            "datos_sinteticos": False,
        }
        (ruta,) = generar_todas([ind], tmp_path)
        assert ruta.exists()


def test_las_consultas_no_piden_datos_personales() -> None:
    for nombre, sql in CONSULTAS.items():
        texto = sql.lower()
        assert "email" not in texto and "mensaje" not in texto and "intencion" not in texto, nombre
        assert " h.nombre" not in texto and "select nombre" not in texto
        if nombre in ("usuarios", "habitos"):
            assert "nombre" not in texto, nombre


def test_configuracion_lee_secretos_de_archivos(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    for nombre, valor in (
        ("kaizen_etl_db_password", "pg"),
        ("kaizen_mongo_etl_password", "mg"),
        ("kaizen_analitica_hmac_key", LLAVE),
    ):
        (tmp_path / nombre).write_text(valor + "\n")
    monkeypatch.setenv("KAIZEN_ETL_HOY", "2026-11-25")
    cfg = ConfiguracionEtl(_secrets_dir=tmp_path)  # type: ignore[call-arg]
    assert cfg.etl_db_password.get_secret_value() == "pg"
    assert cfg.hoy() == date(2026, 11, 25)
    monkeypatch.delenv("KAIZEN_ETL_HOY")
    assert ConfiguracionEtl(_secrets_dir=tmp_path).hoy() == datetime.now(UTC).date()  # type: ignore[call-arg]


def test_extractor_lee_cada_consulta_en_una_transaccion_de_solo_lectura() -> None:
    from kaizen.etl.extraccion import ExtractorPostgres

    ejecutadas = []

    class Cursor:
        description = [type("D", (), {"name": "a"})()]

        def __enter__(self):
            return self

        def __exit__(self, *a):
            return False

        def execute(self, sql):
            ejecutadas.append(sql)

        def fetchall(self):
            return [(1,), (2,)]

    class Conexion:
        read_only = False
        isolation_level = None

        def __enter__(self):
            return self

        def __exit__(self, *a):
            return False

        def transaction(self):
            return self

        def cursor(self):
            return Cursor()

    conexion = Conexion()
    datos = ExtractorPostgres(lambda: conexion).extraer()  # type: ignore[arg-type,return-value]
    assert conexion.read_only is True
    assert len(ejecutadas) == len(CONSULTAS)
    assert datos.filas() == {k: 2 for k in CONSULTAS}
    assert isinstance(datos.usuarios, pd.DataFrame)
