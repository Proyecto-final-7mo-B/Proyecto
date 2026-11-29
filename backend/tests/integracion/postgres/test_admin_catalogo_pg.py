"""Catálogo de administración contra el PostgreSQL local (sin dejar cambios).

Crear o editar categorías cambia el catálogo para siempre (no se borran: se desactivan), así que
aquí solo se lee el árbol y se prueban rechazos de la base que hacen rollback. Crear, editar y
guardar referencias se probó a mano sobre una copia de la base (kaizen_tmp) y con el falso.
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
ADMIN = "/api/v1/admin"


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


@pytest.fixture(scope="module")
def admin(cliente: TestClient) -> dict[str, str]:
    r = cliente.post("/api/v1/auth/login", json={"email": "admin@kaizen.test", "contrasena": DEMO})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['token_acceso']}"}


def test_arbol_y_rechazos(cliente: TestClient, admin: dict[str, str]) -> None:
    r = cliente.get(f"{ADMIN}/categorias", headers=admin)
    assert r.status_code == 200, r.text
    arbol = r.json()
    publico = cliente.get("/api/v1/categorias", headers=admin).json()
    activas = [c for c in arbol if c["activa"]]
    assert [c["id"] for c in activas] == [c["id"] for c in publico]  # mismo orden
    ejercicio = next(c for c in arbol if c["clave"] == "ejercicio")
    aerobico = next(s for s in ejercicio["subcategorias"] if s["clave"] == "aerobico_moderado")
    assert aerobico["activa"] is True and aerobico["referencia"]["unidad_base"] == "min"

    # nombre repetido: KZ013 (la base hace rollback, no queda nada)
    r = cliente.post(f"{ADMIN}/categorias", json={"nombre": ejercicio["nombre"]}, headers=admin)
    assert r.status_code == 409 and r.json()["type"].endswith("/nombre-duplicado")

    # km no tiene factor 1: la base rechaza la unidad base (KZ011) y no guarda nada
    referencia = aerobico["referencia"] | {"unidad_base": "km"}
    r = cliente.put(
        f"{ADMIN}/subcategorias/{aerobico['id']}/referencia", json=referencia, headers=admin
    )
    assert r.status_code == 422, r.text
    despues = cliente.get(f"{ADMIN}/categorias", headers=admin).json()
    assert despues == arbol

    r = cliente.patch(f"{ADMIN}/categorias/{uuid.uuid4()}", json={"activa": False}, headers=admin)
    assert r.status_code == 404
