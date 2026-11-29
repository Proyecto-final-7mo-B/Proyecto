"""Renovar y salir contra el PostgreSQL local: rotación, reutilización y revocación reales.

Se salta sin base: corre con KAIZEN_PRUEBAS_INTEGRACION=1 y el .env de desarrollo.
"""

import os
from collections.abc import Iterator
from typing import Any

import pytest
from fastapi.testclient import TestClient

pytestmark = pytest.mark.skipif(
    os.environ.get("KAIZEN_PRUEBAS_INTEGRACION") != "1",
    reason="sin base de datos local (KAIZEN_PRUEBAS_INTEGRACION=1 para correrla)",
)

DEMO = os.environ.get("KAIZEN_DEMO_PASSWORD", "KaizenDemo2026!")
RENOVAR = "/api/v1/auth/renovar"


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


def login(cliente: TestClient) -> dict[str, Any]:
    r = cliente.post("/api/v1/auth/login", json={"email": "demo@kaizen.test", "contrasena": DEMO})
    assert r.status_code == 200, r.text
    datos: dict[str, Any] = r.json()
    return datos


def test_rotacion_y_reutilizacion(cliente: TestClient) -> None:
    viejo = login(cliente)["token_renovacion"]
    r = cliente.post(RENOVAR, json={"token_renovacion": viejo})
    assert r.status_code == 200, r.text
    nuevo = r.json()
    assert nuevo["usuario"]["rol"] == "usuario"
    cabecera = {"Authorization": f"Bearer {nuevo['token_acceso']}"}
    assert cliente.get("/api/v1/habitos", headers=cabecera).status_code == 200
    # volver a usar el viejo: la base marca toda la familia como revocada
    r = cliente.post(RENOVAR, json={"token_renovacion": viejo})
    assert r.json()["type"].endswith("/token-reutilizado")
    r = cliente.post(RENOVAR, json={"token_renovacion": nuevo["token_renovacion"]})
    assert r.json()["type"].endswith("/token-invalido")


def test_salir(cliente: TestClient) -> None:
    datos = login(cliente)
    cabecera = {"Authorization": f"Bearer {datos['token_acceso']}"}
    cuerpo = {"token_renovacion": datos["token_renovacion"]}
    assert cliente.post("/api/v1/auth/salir", json=cuerpo, headers=cabecera).status_code == 204
    r = cliente.post(RENOVAR, json=cuerpo)
    assert (r.status_code, r.json()["type"].split("/")[-1]) == (401, "token-invalido")
