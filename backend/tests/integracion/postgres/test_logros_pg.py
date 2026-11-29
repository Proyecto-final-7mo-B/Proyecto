"""GET /logros contra el PostgreSQL local con el usuario demo (solo lectura).

Se salta sin base: corre con KAIZEN_PRUEBAS_INTEGRACION=1 y el .env de desarrollo.
"""

import os
from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient

pytestmark = pytest.mark.skipif(
    os.environ.get("KAIZEN_PRUEBAS_INTEGRACION") != "1",
    reason="sin base de datos local (KAIZEN_PRUEBAS_INTEGRACION=1 para correrla)",
)

DEMO = os.environ.get("KAIZEN_DEMO_PASSWORD", "KaizenDemo2026!")


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


def test_logros_del_demo(cliente: TestClient) -> None:
    r = cliente.post("/api/v1/auth/login", json={"email": "demo@kaizen.test", "contrasena": DEMO})
    assert r.status_code == 200, r.text
    demo = {"Authorization": f"Bearer {r.json()['token_acceso']}"}
    r = cliente.get("/api/v1/logros", headers=demo)
    assert r.status_code == 200, r.text
    logros = r.json()
    assert len(logros) == 10 and logros[0]["clave"] == "racha_7"  # el orden del catálogo
    nombres = {h["id"]: h["nombre"] for h in cliente.get("/api/v1/habitos", headers=demo).json()}
    for logro in logros:
        assert 0 <= logro["progreso"] <= logro["objetivo"]
        if logro["obtenido"]:
            assert logro["progreso"] == logro["objetivo"] and logro["obtenido_en"]
        else:
            assert logro["obtenido_en"] is None and logro["habito"] is None
        if logro["habito"] and logro["habito"]["id"] in nombres:
            assert logro["habito"]["nombre"] == nombres[logro["habito"]["id"]]
