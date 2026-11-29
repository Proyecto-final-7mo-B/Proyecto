"""Escalera contra el PostgreSQL local, con el usuario demo (solo lectura).

Responder una sugerencia la gasta, así que aquí solo se prueba lo que no cambia los datos:
la lista, la escalera de cada hábito y el 404. Aceptar y rechazar se prueban con el
repositorio falso (tests/api/test_escalera.py).
Se salta sin base: corre con KAIZEN_PRUEBAS_INTEGRACION=1 y el .env de desarrollo.
"""

import os
import uuid
from collections.abc import Iterator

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


def test_sugerencias_y_escalera_del_demo(cliente: TestClient, demo: dict[str, str]) -> None:
    r = cliente.get("/api/v1/escalera/sugerencias", headers=demo)
    assert r.status_code == 200, r.text
    pendientes = {s["habito_id"]: s for s in r.json()}
    assert all(s["estado"] == "pendiente" for s in pendientes.values())

    habitos = cliente.get("/api/v1/habitos", headers=demo).json()
    assert habitos
    for h in habitos:
        r = cliente.get(f"/api/v1/habitos/{h['id']}/escalera", headers=demo)
        assert r.status_code == 200, r.text
        e = r.json()
        assert e["meta_actual"] == h["meta"]
        assert e["niveles"] and e["niveles"][-1]["hasta"] is None  # el vigente no tiene fin
        assert e["niveles"][-1]["nivel"] == e["nivel_actual"]
        pendiente = pendientes.get(h["id"])
        if pendiente:
            assert e["sugerencia_pendiente"]["id"] == pendiente["id"]
        else:
            assert e["sugerencia_pendiente"] is None
        assert all(c["estado"] != "pendiente" for c in e["historial"])


def test_responder_sugerencia_que_no_existe_404(cliente: TestClient, demo: dict[str, str]) -> None:
    r = cliente.post(
        f"/api/v1/escalera/sugerencias/{uuid.uuid4()}/respuesta",
        json={"aceptar": True},
        headers=demo,
    )
    assert r.status_code == 404
