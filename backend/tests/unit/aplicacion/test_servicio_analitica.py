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
