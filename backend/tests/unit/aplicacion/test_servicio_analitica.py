"""Formato de fechas del panel y caché de 60 s del servicio de analítica."""

import uuid
from datetime import UTC, date, datetime, timedelta, timezone

from conftest import HMAC_HEX, FuenteAnaliticaFalsa, Reloj, RepoLaboratorioFalso
from kaizen.aplicacion.puertos import UsuarioActual
from kaizen.aplicacion.servicios.analitica import ServicioAnalitica, dia, formato_panel, instante
from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac

ADMIN = UsuarioActual(id=uuid.uuid4(), region="MX-NORTE", rol="admin")


def test_instante_siempre_en_utc_con_z() -> None:
    assert instante(datetime(2026, 11, 28, 18, 20, 4, 123000, tzinfo=UTC)) == "2026-11-28T18:20:04Z"
    menos6 = timezone(timedelta(hours=-6))
    assert instante(datetime(2026, 11, 28, 12, 0, tzinfo=menos6)) == "2026-11-28T18:00:00Z"
    assert instante(datetime(2026, 11, 28, 18, 0)) == "2026-11-28T18:00:00Z"  # sin zona = UTC
    assert instante(None) is None


def test_dia_como_fecha() -> None:
    assert dia(datetime(2026, 11, 27, tzinfo=UTC)) == "2026-11-27"
    assert dia(date(2026, 11, 27)) == "2026-11-27"
    assert dia("2026-11-27") == "2026-11-27"


def test_formato_del_panel() -> None:
    ahora = datetime(2026, 11, 28, 18, 20, 4, tzinfo=UTC)
    doc = {
        "generado_en": ahora,
        "proxima_corrida": ahora + timedelta(hours=3),
        "resumen": {"dia": datetime(2026, 11, 27, tzinfo=UTC), "usuarios_activos": 542},
        "indicadores": [
            {
                "codigo": "I1",
                "periodo": {
                    "desde": datetime(2026, 8, 30, tzinfo=UTC),
                    "hasta": datetime(2026, 11, 27, tzinfo=UTC),
                },
                "series": [{"etiqueta": "2026-11-27", "valor": 58.9}],
                "generado_en": ahora,
            }
        ],
        "etl": {"inicio": ahora},
    }
    salida = formato_panel(doc)
    assert salida["generado_en"] == "2026-11-28T18:20:04Z"
    assert salida["proxima_corrida"] == "2026-11-28T21:20:04Z"
    assert salida["resumen"] == {"dia": "2026-11-27", "usuarios_activos": 542}
    i1 = salida["indicadores"][0]
    assert i1["periodo"] == {"desde": "2026-08-30", "hasta": "2026-11-27"}
    assert i1["generado_en"] == "2026-11-28T18:20:04Z"
    assert salida["etl"]["inicio"] == "2026-11-28T18:20:04Z"  # cualquier otra fecha: instante
    assert isinstance(doc["resumen"]["dia"], datetime)  # no cambia el original


def test_el_panel_se_guarda_60_segundos() -> None:
    fuente, reloj = FuenteAnaliticaFalsa(), Reloj()
    servicio = ServicioAnalitica(fuente, RepoLaboratorioFalso(), GeneradorHmac(HMAC_HEX), reloj)
    fuente.panel_admin = {"generado_en": reloj.ahora, "resumen": {}, "indicadores": []}
    primero = servicio.panel(ADMIN)
    fuente.apagada = True  # aunque MongoDB se caiga, en 60 s se responde lo guardado
    reloj.ahora += timedelta(seconds=59)
    assert servicio.panel(ADMIN) == primero
    fuente.apagada = False
    fuente.panel_admin = {"generado_en": reloj.ahora, "resumen": {"dia": None}, "indicadores": []}
    reloj.ahora += timedelta(seconds=2)
    assert servicio.panel(ADMIN)["resumen"] == {"dia": None}


# ---------------------------------------------------------------- gráficas (v1.11)


def _panel_con_i3(generado: datetime) -> dict[str, object]:
    return {
        "generado_en": generado,
        "resumen": {},
        "indicadores": [
            {
                "codigo": "I3",
                "titulo": "Usuarios activos por región",
                "grafica": "barras",
                "series": [{"etiqueta": "MX-NORTE", "valor": 265.6}],
            }
        ],
    }


def test_la_grafica_se_dibuja_una_vez_por_corrida_del_etl() -> None:
    fuente, reloj = FuenteAnaliticaFalsa(), Reloj()
    dibujos: list[str] = []

    def graficador(indicador: dict[str, object]) -> bytes:
        dibujos.append(str(indicador["codigo"]))
        return b"\x89PNG-" + str(len(dibujos)).encode()

    servicio = ServicioAnalitica(
        fuente, RepoLaboratorioFalso(), GeneradorHmac(HMAC_HEX), reloj, graficador=graficador
    )
    fuente.panel_admin = _panel_con_i3(datetime(2026, 11, 28, 18, 0, tzinfo=UTC))
    assert servicio.grafica(ADMIN, "I3") == b"\x89PNG-1"
    assert servicio.grafica(ADMIN, "I3") == b"\x89PNG-1"
    reloj.ahora += timedelta(minutes=5)  # pasa la caché del panel, pero es la misma corrida
    assert servicio.grafica(ADMIN, "I3") == b"\x89PNG-1"
    assert dibujos == ["I3"]

    fuente.panel_admin = _panel_con_i3(datetime(2026, 11, 28, 21, 0, tzinfo=UTC))  # corrida nueva
    reloj.ahora += timedelta(minutes=5)
    assert servicio.grafica(ADMIN, "I3") == b"\x89PNG-2"
    assert dibujos == ["I3", "I3"]


def test_grafica_de_un_indicador_que_no_existe_o_sin_tipo_conocido() -> None:
    import pytest

    from kaizen.dominio.excepciones import NoEncontrado, RolInsuficiente

    fuente = FuenteAnaliticaFalsa()
    servicio = ServicioAnalitica(fuente, RepoLaboratorioFalso(), GeneradorHmac(HMAC_HEX), Reloj())
    panel = _panel_con_i3(datetime(2026, 11, 28, 18, 0, tzinfo=UTC))
    panel["indicadores"].append({"codigo": "I9", "titulo": "?", "grafica": "pastel", "series": []})  # type: ignore[attr-defined]
    fuente.panel_admin = panel
    with pytest.raises(NoEncontrado):
        servicio.grafica(ADMIN, "I5")
    with pytest.raises(NoEncontrado):
        servicio.grafica(ADMIN, "I9")
    with pytest.raises(RolInsuficiente):
        servicio.grafica(UsuarioActual(id=uuid.uuid4(), region="LATAM", rol="usuario"), "I3")
    assert servicio.grafica(ADMIN, "I3").startswith(b"\x89PNG\r\n\x1a\n"), (
        "con Matplotlib de verdad"
    )
