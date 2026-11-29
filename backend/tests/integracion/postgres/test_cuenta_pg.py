"""La cuenta contra el PostgreSQL local: rectificar, consentimiento, contraseña, datos y borrar.

Crea una cuenta nueva (@kaizen.test), la usa de punta a punta y al final la borra.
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

ZONA = {"X-Zona-Horaria": "America/Mexico_City"}
CLAVE = "Cuenta-de-prueba-2026"
NUEVA = "Cuenta-nueva-de-prueba-2026"


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


def test_la_cuenta_de_punta_a_punta(cliente: TestClient) -> None:
    correo = f"cuenta-{uuid.uuid4().hex[:10]}@kaizen.test"
    datos = {
        "nombre": "Prueba cuenta",
        "email": correo,
        "contrasena": CLAVE,
        "pais": "MX",
        "estado": "CMX",
        "acepta_aviso": True,
        "consiente_senales": True,
    }
    r = cliente.post("/api/v1/auth/registro", json=datos)
    assert r.status_code == 201, r.text
    yo = {"Authorization": f"Bearer {r.json()['token_acceso']}"} | ZONA
    otro_dispositivo = cliente.post(
        "/api/v1/auth/login", json={"email": correo, "contrasena": CLAVE}
    ).json()["token_renovacion"]

    r = cliente.get("/api/v1/cuenta", headers=yo)
    assert r.status_code == 200, r.text
    assert r.json()["email"] == correo and r.json()["consentimiento_senales"] is True

    r = cliente.patch("/api/v1/cuenta", json={"nombre": "Nombre corregido"}, headers=yo)
    assert r.status_code == 200 and r.json()["nombre"] == "Nombre corregido"

    senal = {"fecha": "2026-11-20", "animo": 4, "energia": 3}
    assert cliente.post("/api/v1/senales", json=senal, headers=yo).status_code == 200
    r = cliente.put("/api/v1/cuenta/consentimientos", json={"senales": False}, headers=yo)
    assert r.json() == {"senales": False, "senales_borradas": 1}
    assert cliente.post("/api/v1/senales", json=senal, headers=yo).status_code == 403
    r = cliente.put("/api/v1/cuenta/consentimientos", json={"senales": True}, headers=yo)
    assert r.json() == {"senales": True, "senales_borradas": 0}

    r = cliente.put(
        "/api/v1/cuenta/contrasena",
        json={"actual": "no-es-la-buena-123", "nueva": NUEVA},
        headers=yo,
    )
    assert r.status_code == 401
    r = cliente.put("/api/v1/cuenta/contrasena", json={"actual": CLAVE, "nueva": NUEVA}, headers=yo)
    assert r.status_code == 204, r.text
    r = cliente.post("/api/v1/auth/renovar", json={"token_renovacion": otro_dispositivo})
    assert r.status_code == 401  # la sesión del otro dispositivo se cerró
    assert cliente.get("/api/v1/cuenta", headers=yo).status_code == 200  # esta sigue

    r = cliente.get("/api/v1/cuenta/datos", headers=yo)
    assert r.status_code == 200, r.text
    assert "attachment" in r.headers["Content-Disposition"]
    exportado = r.json()
    assert exportado["cuenta"]["nombre"] == "Nombre corregido"
    assert exportado["senales"] == [] and exportado["capsulas"] == []
    assert exportado["cuenta"]["fecha_registro"].endswith("Z")

    r = cliente.request("DELETE", "/api/v1/cuenta", json={"contrasena": CLAVE}, headers=yo)
    assert r.status_code == 401  # ya es la nueva
    r = cliente.request("DELETE", "/api/v1/cuenta", json={"contrasena": NUEVA}, headers=yo)
    assert r.status_code == 204, r.text
    r = cliente.post("/api/v1/auth/login", json={"email": correo, "contrasena": NUEVA})
    assert r.status_code == 401
    assert cliente.get("/api/v1/cuenta", headers=yo).status_code == 404


def test_datos_del_demo_con_capsulas_abiertas(cliente: TestClient) -> None:
    demo = os.environ.get("KAIZEN_DEMO_PASSWORD", "KaizenDemo2026!")
    r = cliente.post(
        "/api/v1/auth/login", json={"email": "usuario016@kaizen.test", "contrasena": demo}
    )
    if r.status_code != 200:
        pytest.skip("los datos sintéticos no traen a usuario016")
    yo = {"Authorization": f"Bearer {r.json()['token_acceso']}"} | ZONA
    datos = cliente.get("/api/v1/cuenta/datos", headers=yo).json()
    assert datos["habitos"] and datos["registros"]
    abiertas = [c for c in datos["capsulas"] if c["estado"] == "abierta"]
    assert abiertas and all(c["mensaje"] for c in abiertas)
    assert all(c["mensaje"] is None for c in datos["capsulas"] if c["estado"] == "sellada")
