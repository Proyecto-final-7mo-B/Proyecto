"""Señales contra el PostgreSQL local: upsert, RLS, trigger T8 (consentimiento) y escala 1-5.

Crea dos cuentas nuevas con correos al azar (@kaizen.test): una que consiente las señales y
otra que no. Se salta sin base: corre con KAIZEN_PRUEBAS_INTEGRACION=1 y el .env de desarrollo.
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

SENALES = "/api/v1/senales"
ZONA = {"X-Zona-Horaria": "America/Mexico_City"}


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


def cuenta(cliente: TestClient, consiente: bool) -> dict[str, str]:
    datos = {
        "nombre": "Prueba señales",
        "email": f"senales-{uuid.uuid4().hex[:10]}@kaizen.test",
        "contrasena": "Senales-de-prueba-2026",
        "pais": "MX",
        "estado": "NLE",
        "acepta_aviso": True,
        "consiente_senales": consiente,
    }
    r = cliente.post("/api/v1/auth/registro", json=datos)
    assert r.status_code == 201, r.text
    return {"Authorization": f"Bearer {r.json()['token_acceso']}"} | ZONA


def test_guardar_reemplazar_y_consultar(cliente: TestClient) -> None:
    con = cuenta(cliente, consiente=True)
    r = cliente.post(SENALES, json={"fecha": "2026-11-20", "animo": 4, "energia": 3}, headers=con)
    assert r.status_code == 200, r.text
    assert r.json() == {"fecha": "2026-11-20", "animo": 4, "energia": 3}
    r = cliente.post(SENALES, json={"fecha": "2026-11-20", "animo": 2, "energia": 5}, headers=con)
    assert r.status_code == 200, r.text  # mismo día: se reemplaza (ON CONFLICT)
    cliente.post(SENALES, json={"fecha": "2026-11-18", "animo": 3, "energia": 3}, headers=con)

    rango = {"desde": "2026-11-01", "hasta": "2026-11-30"}
    r = cliente.get(SENALES, params=rango, headers=con)
    assert r.status_code == 200, r.text
    assert r.json() == [
        {"fecha": "2026-11-18", "animo": 3, "energia": 3},
        {"fecha": "2026-11-20", "animo": 2, "energia": 5},
    ]

    otra = cuenta(cliente, consiente=True)  # la RLS no deja ver las señales de otro usuario
    assert cliente.get(SENALES, params=rango, headers=otra).json() == []


def test_sin_consentimiento_la_base_responde_kz008(cliente: TestClient) -> None:
    sin = cuenta(cliente, consiente=False)
    r = cliente.post(SENALES, json={"fecha": "2026-11-20", "animo": 4, "energia": 3}, headers=sin)
    assert r.status_code == 403, r.text
    assert r.json()["type"].endswith("/consentimiento-requerido")
