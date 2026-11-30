"""Administración contra el PostgreSQL local con admin@kaizen.test.

Lee usuarios y métricas, y suspende y reactiva una cuenta nueva (@kaizen.test) creada aquí.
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
USUARIOS = "/api/v1/admin/usuarios"


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


@pytest.fixture(scope="module")
def admin(cliente: TestClient) -> tuple[dict[str, str], str]:
    r = cliente.post("/api/v1/auth/login", json={"email": "admin@kaizen.test", "contrasena": DEMO})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['token_acceso']}"}, r.json()["usuario"]["id"]


def test_usuarios_y_metricas(cliente: TestClient, admin: tuple[dict[str, str], str]) -> None:
    cabeceras, _ = admin
    r = cliente.get(USUARIOS, params={"por_pagina": 5}, headers=cabeceras)
    assert r.status_code == 200, r.text
    pagina = r.json()
    assert pagina["total"] > 5 and len(pagina["elementos"]) == 5
    assert all("***@***" in u["email_mascara"] for u in pagina["elementos"])

    r = cliente.get(USUARIOS, params={"email": "DEMO@kaizen.test"}, headers=cabeceras)
    assert r.json()["total"] == 1
    assert r.json()["elementos"][0]["email_mascara"].startswith("d***@")

    r = cliente.get(USUARIOS, params={"suspendido": "true"}, headers=cabeceras)
    assert all(u["suspendido"] for u in r.json()["elementos"])

    r = cliente.get("/api/v1/admin/metricas", headers=cabeceras)
    assert r.status_code == 200, r.text
    metricas = r.json()
    assert metricas["resumen"]["categorias_activas"] >= 5
    assert all(g["usuarios"] >= 5 for g in metricas["por_region"])  # k-anonimato

    assert cliente.get("/api/v1/admin/cluster", headers=cabeceras).status_code == 503
    assert cliente.get("/api/v1/salud/listo").status_code == 200


def test_suspender_y_reactivar(cliente: TestClient, admin: tuple[dict[str, str], str]) -> None:
    cabeceras, admin_id = admin
    correo = f"suspension-{uuid.uuid4().hex[:10]}@kaizen.test"
    datos = {
        "nombre": "Prueba suspensión",
        "email": correo,
        "contrasena": "Suspension-de-prueba-2026",
        "pais": "MX",
        "estado": "NLE",
        "acepta_aviso": True,
    }
    r = cliente.post("/api/v1/auth/registro", json=datos)
    assert r.status_code == 201, r.text
    usuario_id = r.json()["usuario"]["id"]
    renovacion = r.json()["token_renovacion"]

    url = f"{USUARIOS}/{usuario_id}"
    r = cliente.patch(url, json={"suspendido": True, "motivo": "Prueba"}, headers=cabeceras)
    assert r.status_code == 200, r.text
    assert r.json()["suspendido"] is True and r.json()["suspension_motivo"] == "Prueba"
    r = cliente.post("/api/v1/auth/renovar", json={"token_renovacion": renovacion})
    assert r.status_code in (401, 403)  # sus sesiones se cerraron
    r = cliente.post(
        "/api/v1/auth/login", json={"email": correo, "contrasena": datos["contrasena"]}
    )
    assert r.status_code == 403

    r = cliente.patch(url, json={"suspendido": False}, headers=cabeceras)
    assert r.json()["suspendido"] is False and r.json()["suspension_motivo"] is None
    r = cliente.post(
        "/api/v1/auth/login", json={"email": correo, "contrasena": datos["contrasena"]}
    )
    assert r.status_code == 200

    yo = cliente.patch(
        f"{USUARIOS}/{admin_id}", json={"suspendido": True, "motivo": "Prueba"}, headers=cabeceras
    )
    assert yo.status_code == 403


def test_pagina_despues_de_la_ultima(
    cliente: TestClient, admin: tuple[dict[str, str], str]
) -> None:
    cabeceras, _ = admin
    total = cliente.get(USUARIOS, headers=cabeceras).json()["total"]
    r = cliente.get(USUARIOS, params={"pagina": 9999, "por_pagina": 100}, headers=cabeceras)
    assert r.json()["elementos"] == [] and r.json()["total"] == total
