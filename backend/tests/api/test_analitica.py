"""GET /admin/analitica y GET /laboratorio/perspectivas (contrato v1.8), con MongoDB falso.

Son las pruebas de la sección 6 del PDF de analítica v1.8 de Jael.
"""

import hashlib
import hmac
import uuid
from datetime import UTC, datetime, timedelta
from uuid import UUID

import pytest
from fastapi.testclient import TestClient

from conftest import HMAC_HEX, FuenteAnaliticaFalsa, Reloj, RepoLaboratorioFalso
from kaizen.dominio.reglas.laboratorio import HabitoLaboratorio

PANEL = "/api/v1/admin/analitica"
LAB = "/api/v1/laboratorio/perspectivas"
GENERADO = datetime(2026, 11, 28, 18, 20, 4, tzinfo=UTC)


def sdn(usuario_id: UUID) -> str:
    """El seudónimo como lo calcula el ETL: HMAC-SHA256(llave, str(usuario_id).lower())."""
    return hmac.new(
        bytes.fromhex(HMAC_HEX), str(usuario_id).lower().encode(), hashlib.sha256
    ).hexdigest()


def panel_del_etl() -> dict[str, object]:
    return {
        "generado_en": GENERADO,
        "proxima_corrida": GENERADO + timedelta(hours=3),
        "datos_sinteticos": True,
        "resumen": {
            "dia": datetime(2026, 11, 27, tzinfo=UTC),
            "usuarios_activos": 542,
            "por_region": [{"region": "MX-NORTE", "usuarios_activos": 178}],
        },
        "indicadores": [
            {
                "codigo": "I1",
                "titulo": "Cumplimiento diario",
                "grafica": "lineas",
                "periodo": {
                    "desde": datetime(2026, 8, 30, tzinfo=UTC),
                    "hasta": datetime(2026, 11, 27, tzinfo=UTC),
                },
                "series": [{"etiqueta": "2026-11-27", "valor": 58.9, "semanal": 55.3, "n": 512}],
                "nota": None,
                "generado_en": GENERADO,
            }
        ],
        "etl": {"version": "0.2.0", "completa": True},
    }


# ---------------------------------------------------------------- /admin/analitica


def test_analitica_admin_200_con_las_fechas_del_contrato(
    cliente: TestClient, cabeceras_admin: dict[str, str], fuente_analitica: FuenteAnaliticaFalsa
) -> None:
    fuente_analitica.panel_admin = panel_del_etl()
    r = cliente.get(PANEL, headers=cabeceras_admin)
    assert r.status_code == 200, r.text
    p = r.json()
    assert "_id" not in p
    assert p["generado_en"] == "2026-11-28T18:20:04Z"
    assert p["proxima_corrida"] == "2026-11-28T21:20:04Z"
    assert p["resumen"]["dia"] == "2026-11-27"
    assert p["resumen"]["por_region"][0] == {"region": "MX-NORTE", "usuarios_activos": 178}
    i1 = p["indicadores"][0]
    assert i1["periodo"] == {"desde": "2026-08-30", "hasta": "2026-11-27"}
    assert i1["generado_en"] == "2026-11-28T18:20:04Z"
    assert i1["series"][0]["semanal"] == 55.3
    assert p["etl"] == {"version": "0.2.0", "completa": True}


def test_analitica_usuario_normal_403(
    cliente: TestClient, cabeceras: dict[str, str], fuente_analitica: FuenteAnaliticaFalsa
) -> None:
    fuente_analitica.panel_admin = panel_del_etl()
    r = cliente.get(PANEL, headers=cabeceras)
    assert r.status_code == 403
    assert r.json()["type"].endswith("/rol-insuficiente")


def test_analitica_sin_token_401(cliente: TestClient) -> None:
    assert cliente.get(PANEL).status_code == 401


@pytest.mark.parametrize("caso", ["sin_documento", "mongo_apagado"])
def test_analitica_503(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    fuente_analitica: FuenteAnaliticaFalsa,
    caso: str,
) -> None:
    if caso == "mongo_apagado":
        fuente_analitica.panel_admin = panel_del_etl()
        fuente_analitica.apagada = True
    r = cliente.get(PANEL, headers=cabeceras_admin)
    assert r.status_code == 503
    assert r.headers["content-type"] == "application/problem+json"
    assert r.json()["type"].endswith("/analitica-no-disponible")


# ---------------------------------------------------------------- /admin/analitica/graficas (v1.11)

GRAFICA = "/api/v1/admin/analitica/graficas"


def panel_con_los_ocho() -> dict[str, object]:
    """Un indicador de cada tipo, con las formas que deja el ETL (contrato §6.10)."""
    base = panel_del_etl()
    periodo = {
        "desde": datetime(2026, 8, 30, tzinfo=UTC),
        "hasta": datetime(2026, 11, 27, tzinfo=UTC),
    }

    def ind(
        codigo: str, grafica: str, series: list[dict[str, object]], **extra: object
    ) -> dict[str, object]:
        return {
            "codigo": codigo,
            "titulo": f"Indicador {codigo}",
            "pregunta": "¿Prueba?",
            "grafica": grafica,
            "origen": "pruebas",
            "datos_sinteticos": True,
            "periodo": periodo,
            "ejes": {"x": "x", "y": "y"},
            "series": series,
            "nota": None,
            "generado_en": GENERADO,
        } | extra

    base["indicadores"] = [
        ind(
            "I1",
            "lineas",
            [
                {
                    "etiqueta": f"2026-11-{d:02d}",
                    "valor": 50.0 + d,
                    "semanal": 52.0 + d / 2,
                    "n": 500,
                }
                for d in range(1, 28)
            ],
        ),
        ind(
            "I2",
            "boxplot",
            [
                {
                    "etiqueta": "Salud",
                    "min": 0,
                    "q1": 3,
                    "mediana": 8,
                    "q3": 17,
                    "max": 71,
                    "promedio": 11.4,
                    "n": 688,
                }
            ],
        ),
        ind("I3", "barras", [{"etiqueta": "MX-NORTE", "valor": 265.6, "registrados": 322}]),
        ind(
            "I4",
            "barras_agrupadas",
            [
                {
                    "etiqueta": "Subir · constancia alta",
                    "tipo": "subir",
                    "motivo": "cumplimiento_alto",
                    "antes": 61.2,
                    "despues": 70.4,
                    "n": 214,
                }
            ],
        ),
        ind(
            "I5",
            "mapa_calor",
            [
                {"etiqueta": "Ejercicio", "variable": "animo", "valor": 0.31, "n": 412},
                {"etiqueta": "Ejercicio", "variable": "energia", "valor": 0.48, "n": 412},
            ],
        ),
        ind(
            "I6",
            "barras_agrupadas",
            [
                {
                    "etiqueta": "30 días",
                    "con_capsula": 86.5,
                    "sin_capsula": 87.9,
                    "n_con_capsula": 203,
                    "n_sin_capsula": 1544,
                }
            ],
        ),
        ind(
            "I7",
            "barras_apiladas",
            [
                {
                    "etiqueta": "Sueño",
                    "categoria": "Salud",
                    "n": 189,
                    "bajo": 31,
                    "optimo": 140,
                    "alto": 18,
                    "excesivo": 0,
                    "sin_referencia": 0,
                }
            ],
        ),
        ind("I8", "barras", [], nota="Todavía no hay usuarios con 30 días"),
    ]
    return base


@pytest.mark.parametrize("codigo", [f"I{n}" for n in range(1, 9)])
def test_grafica_de_matplotlib_como_png(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    fuente_analitica: FuenteAnaliticaFalsa,
    codigo: str,
) -> None:
    fuente_analitica.panel_admin = panel_con_los_ocho()
    r = cliente.get(f"{GRAFICA}/{codigo}", headers=cabeceras_admin)
    assert r.status_code == 200, r.text
    assert r.headers["content-type"] == "image/png"
    assert r.headers["cache-control"] == "private, max-age=60"
    assert r.content.startswith(b"\x89PNG\r\n\x1a\n")
    assert len(r.content) > 5_000  # una gráfica de verdad, no una imagen vacía


def test_grafica_usuario_normal_403_y_sin_token_401(
    cliente: TestClient, cabeceras: dict[str, str], fuente_analitica: FuenteAnaliticaFalsa
) -> None:
    fuente_analitica.panel_admin = panel_con_los_ocho()
    r = cliente.get(f"{GRAFICA}/I1", headers=cabeceras)
    assert r.status_code == 403
    assert r.json()["type"].endswith("/rol-insuficiente")
    assert cliente.get(f"{GRAFICA}/I1").status_code == 401


@pytest.mark.parametrize("codigo", ["I0", "I10", "i1", "X1", "I1.png", "..%2F..%2Fetc"])
def test_grafica_codigo_invalido_422_o_404(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    fuente_analitica: FuenteAnaliticaFalsa,
    codigo: str,
) -> None:
    fuente_analitica.panel_admin = panel_con_los_ocho()
    r = cliente.get(f"{GRAFICA}/{codigo}", headers=cabeceras_admin)
    assert r.status_code in (404, 422)


def test_grafica_de_un_indicador_que_el_etl_no_dejo_404(
    cliente: TestClient, cabeceras_admin: dict[str, str], fuente_analitica: FuenteAnaliticaFalsa
) -> None:
    fuente_analitica.panel_admin = panel_del_etl()  # solo trae I1
    r = cliente.get(f"{GRAFICA}/I7", headers=cabeceras_admin)
    assert r.status_code == 404
    assert r.json()["type"].endswith("/no-encontrado")


def test_grafica_sin_analitica_503(cliente: TestClient, cabeceras_admin: dict[str, str]) -> None:
    r = cliente.get(f"{GRAFICA}/I1", headers=cabeceras_admin)
    assert r.status_code == 503
    assert r.json()["type"].endswith("/analitica-no-disponible")


# ---------------------------------------------------------------- /laboratorio/perspectivas


@pytest.mark.parametrize(
    "semana", ["2026-47", "W47", "2026-W4", "2026-W477", '{"$gt": ""}', "2026-W47' OR 1=1"]
)
def test_perspectivas_semana_invalida_422_y_no_llega_a_mongo(
    cliente: TestClient,
    cabeceras: dict[str, str],
    fuente_analitica: FuenteAnaliticaFalsa,
    semana: str,
) -> None:
    r = cliente.get(LAB, params={"semana": semana}, headers=cabeceras)
    assert r.status_code == 422
    assert fuente_analitica.consultas == []


def test_perspectivas_con_semana_como_objeto_tampoco_pasa(
    cliente: TestClient, cabeceras: dict[str, str], fuente_analitica: FuenteAnaliticaFalsa
) -> None:
    r = cliente.get(f"{LAB}?semana[$gt]=", headers=cabeceras)  # el truco de PHP/Express
    assert r.status_code == 200  # se ignora: no es el parámetro semana
    assert all(isinstance(s, str) and s.count("-W") == 1 for _, s in fuente_analitica.consultas)


def test_perspectivas_sin_documento_200_vacio(
    cliente: TestClient, cabeceras: dict[str, str], usuario_id: UUID
) -> None:
    r = cliente.get(LAB, params={"semana": "2026-W47"}, headers=cabeceras)
    assert r.status_code == 200
    assert r.json() == {
        "semana": "2026-W47",
        "datos_suficientes": False,
        "generado_en": None,
        "perspectivas": [],
    }


def test_perspectivas_semana_por_omision_en_la_zona_del_usuario(
    cliente: TestClient,
    cabeceras: dict[str, str],
    fuente_analitica: FuenteAnaliticaFalsa,
    reloj: Reloj,
    usuario_id: UUID,
) -> None:
    # Lunes 30-nov 03:00 UTC = domingo 29-nov 21:00 en CDMX: hoy−7 = domingo 22 (W47)
    reloj.ahora = datetime(2026, 11, 30, 3, 0, tzinfo=UTC)
    z = {"X-Zona-Horaria": "America/Mexico_City"}
    assert cliente.get(LAB, headers=cabeceras | z).json()["semana"] == "2026-W47"
    z = {"X-Zona-Horaria": "UTC"}  # ya es lunes 30: hoy−7 = lunes 23 (W48)
    assert cliente.get(LAB, headers=cabeceras | z).json()["semana"] == "2026-W48"
    assert fuente_analitica.consultas == [
        (sdn(usuario_id), "2026-W47"),
        (sdn(usuario_id), "2026-W48"),
    ]


def test_seudonimo_igual_que_el_del_etl(
    cliente: TestClient,
    cabeceras: dict[str, str],
    fuente_analitica: FuenteAnaliticaFalsa,
    usuario_id: UUID,
) -> None:
    cliente.get(LAB, params={"semana": "2026-W47"}, headers=cabeceras)
    assert fuente_analitica.consultas == [(sdn(usuario_id), "2026-W47")]
    assert str(usuario_id) not in fuente_analitica.consultas[0][0]


def test_perspectivas_con_habitos_y_textos(
    cliente: TestClient,
    cabeceras: dict[str, str],
    fuente_analitica: FuenteAnaliticaFalsa,
    repo_laboratorio: RepoLaboratorioFalso,
    usuario_id: UUID,
) -> None:
    caminar = HabitoLaboratorio(
        uuid.uuid4(), "Caminar", "Ejercicio", "Actividad aeróbica moderada", "aerobico_moderado"
    )
    pesas = HabitoLaboratorio(uuid.uuid4(), "Pesas", "Ejercicio", "Fuerza", "fuerza")
    leer = HabitoLaboratorio(uuid.uuid4(), "Leer", "Aprendizaje", "Lectura", "lectura")
    repo_laboratorio.habitos[usuario_id] = [caminar, leer, pesas]
    otro = HabitoLaboratorio(uuid.uuid4(), "De otro", "Ejercicio", "Fuerza", "fuerza")
    repo_laboratorio.habitos[uuid.uuid4()] = [otro]  # otro usuario: la RLS no lo deja ver
    fuente_analitica.semanales[(sdn(usuario_id), "2026-W47")] = {
        "semana": "2026-W47",
        "datos_suficientes": True,
        "generado_en": GENERADO,
        "perspectivas": [
            {
                "tipo": "asociacion",
                "categoria": "Ejercicio",
                "variable": "energia",
                "delta": -0.8,
                "dias_con": 9,
                "dias_sin": 8,
            },
            {"tipo": "franja_horaria", "categoria": "Aprendizaje", "franja": "noche"},
            {
                "tipo": "riesgo_abandono",
                "categoria": "Aprendizaje",
                "cumplimiento_7d": 28.6,
                "pendiente_14d": -2.1,
            },
            {
                "tipo": "capsula_cercana",
                "categoria": "Ejercicio",
                "subcategoria": "Fuerza",
                "racha_objetivo": 21,
                "dias_restantes": 2,
            },
            {
                "tipo": "rango_evidencia",
                "categoria": "Ejercicio",
                "subcategoria": "Actividad aeróbica moderada",
                "subcategoria_clave": "aerobico_moderado",
                "zona": "bajo",
                "volumen": 120.0,
                "unidad_base": "min",
                "periodo": "semana",
                "optimo_desde": 150.0,
                "optimo_hasta": 300.0,
                "maximo": None,
                "cita": "OMS 2020",
            },
            {
                "tipo": "habito_formado",
                "categoria": "Aprendizaje",
                "subcategoria": "Lectura",
                "subcategoria_clave": "lectura",
                "dias": 66,
            },
        ],
    }
    r = cliente.get(LAB, params={"semana": "2026-W47"}, headers=cabeceras)
    assert r.status_code == 200, r.text
    p = r.json()
    assert p["datos_suficientes"] is True and p["generado_en"] == "2026-11-28T18:20:04Z"
    aso, franja, riesgo, capsula, rango, formado = p["perspectivas"]

    ids = lambda x: {h["id"] for h in x["habitos"]}  # noqa: E731
    assert ids(aso) == {str(caminar.id), str(pesas.id)}  # por categoría
    assert str(otro.id) not in ids(capsula)
    assert (
        aso["texto"]
        == "Los días que cumples tus hábitos de Ejercicio, tu energía promedio es 0.8 puntos menor"
    )
    assert aso["dias_con"] == 9  # los campos del ETL se pasan tal cual
    assert franja["texto"].endswith("en la noche")
    assert riesgo["texto"].startswith("Tu constancia en Aprendizaje bajó esta semana (29 %)")
    assert capsula["habitos"] == [{"id": str(pesas.id), "nombre": "Pesas"}]  # por subcategoría
    assert capsula["texto"] == "A tu cápsula de Pesas le faltan 2 días de racha"
    assert rango["habitos"] == [{"id": str(caminar.id), "nombre": "Caminar"}]  # por clave
    assert rango["cita"] == "Llevas 120 min esta semana; lo recomendado es 150–300 min"
    assert rango["maximo"] is None
    assert formado["texto"].startswith("Leer llegó a 66 días de práctica")


def test_perspectivas_sin_datos_suficientes_no_consulta_postgres(
    cliente: TestClient,
    cabeceras: dict[str, str],
    fuente_analitica: FuenteAnaliticaFalsa,
    usuario_id: UUID,
) -> None:
    fuente_analitica.semanales[(sdn(usuario_id), "2026-W47")] = {
        "semana": "2026-W47",
        "datos_suficientes": False,
        "generado_en": GENERADO,
        "perspectivas": [],
    }
    r = cliente.get(LAB, params={"semana": "2026-W47"}, headers=cabeceras)
    assert r.json() == {
        "semana": "2026-W47",
        "datos_suficientes": False,
        "generado_en": "2026-11-28T18:20:04Z",
        "perspectivas": [],
    }


def test_perspectivas_mongo_apagado_503(
    cliente: TestClient, cabeceras: dict[str, str], fuente_analitica: FuenteAnaliticaFalsa
) -> None:
    fuente_analitica.apagada = True
    r = cliente.get(LAB, headers=cabeceras)
    assert r.status_code == 503
    assert r.json()["type"].endswith("/analitica-no-disponible")
