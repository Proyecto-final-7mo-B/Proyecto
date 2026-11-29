"""GET /progreso contra el PostgreSQL local, con los datos del demo.

Se salta sin base: corre con KAIZEN_PRUEBAS_INTEGRACION=1 y el .env de desarrollo.
"""

import os
from collections.abc import Iterator
from datetime import date

import pytest
from fastapi.testclient import TestClient

pytestmark = pytest.mark.skipif(
    os.environ.get("KAIZEN_PRUEBAS_INTEGRACION") != "1",
    reason="sin base de datos local (KAIZEN_PRUEBAS_INTEGRACION=1 para correrla)",
)

DEMO = os.environ.get("KAIZEN_DEMO_PASSWORD", "KaizenDemo2026!")
ZONA = {"X-Zona-Horaria": "America/Mexico_City"}


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


@pytest.fixture(scope="module")
def demo(cliente: TestClient) -> dict[str, str]:
    r = cliente.post("/api/v1/auth/login", json={"email": "demo@kaizen.test", "contrasena": DEMO})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['token_acceso']}"} | ZONA


@pytest.mark.parametrize(("periodo", "dias"), [("semana", 7), ("mes", None), ("anio", None)])
def test_progreso_del_demo(
    cliente: TestClient, demo: dict[str, str], periodo: str, dias: int | None
) -> None:
    r = cliente.get("/api/v1/progreso", params={"periodo": periodo}, headers=demo)
    assert r.status_code == 200, r.text
    p = r.json()
    desde, hasta = date.fromisoformat(p["desde"]), date.fromisoformat(p["hasta"])
    assert len(p["por_dia"]) == (hasta - desde).days + 1
    if dias:
        assert len(p["por_dia"]) == dias
    assert p["habitos_activos"] > 0
    assert 0 <= p["cumplimiento"] <= 100  # el demo tiene historial
    assert len(p["por_habito"]) == p["habitos_activos"]
    assert p["mejores_rachas"] == sorted(p["mejores_rachas"], key=lambda m: -m["racha_maxima"])
    a = p["actividad_semanal"]  # el demo tiene "Caminar" (aeróbico moderado)
    assert a is not None and a["recomendado_desde"] == 150
    assert a["equivalente_moderado"] == a["minutos_moderados"] + 2 * a["minutos_vigorosos"]
