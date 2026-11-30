"""Cápsulas contra el PostgreSQL local: cifrado real, permisos por columna, T7 y sp_abrir_capsula.

Crea una cuenta nueva (@kaizen.test) con un hábito y una cápsula, que sigue sellada (racha 0).
La apertura se prueba con una cápsula que los datos sintéticos ya dejaron abierta: abrirla otra
vez no cambia nada y devuelve el mensaje (así se comprueba la llave de desarrollo).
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
CAPSULAS = "/api/v1/capsulas"


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


def nueva_cuenta(cliente: TestClient) -> dict[str, str]:
    datos = {
        "nombre": "Prueba cápsulas",
        "email": f"capsulas-{uuid.uuid4().hex[:10]}@kaizen.test",
        "contrasena": "Capsulas-de-prueba-2026",
        "pais": "MX",
        "estado": "JAL",
        "acepta_aviso": True,
        "consiente_senales": False,
    }
    r = cliente.post("/api/v1/auth/registro", json=datos)
    assert r.status_code == 201, r.text
    return {"Authorization": f"Bearer {r.json()['token_acceso']}"} | ZONA


def test_sellar_listar_y_abrir_antes_de_tiempo(cliente: TestClient) -> None:
    yo = nueva_cuenta(cliente)
    recomendacion = cliente.get("/api/v1/habitos/recomendados", headers=yo).json()[0]
    r = cliente.post(
        "/api/v1/habitos",
        json={"recomendacion_id": recomendacion["id"]},
        headers=yo,
    )
    assert r.status_code == 201, r.text
    habito = r.json()

    cuerpo = {"habito_id": habito["id"], "mensaje": "Para mi yo de 7 días ✨", "racha_objetivo": 7}
    r = cliente.post(CAPSULAS, json=cuerpo | {"tiene_foto": True}, headers=yo)
    assert r.status_code == 201, r.text
    capsula = r.json()
    assert capsula["habito_nombre"] == habito["nombre"] and capsula["estado"] == "sellada"
    assert capsula["progreso"] == 0 and capsula["se_puede_abrir"] is False

    lista = cliente.get(CAPSULAS, params={"estado": "sellada"}, headers=yo).json()
    assert [c["id"] for c in lista] == [capsula["id"]]
    assert cliente.get(CAPSULAS, params={"estado": "abierta"}, headers=yo).json() == []

    r = cliente.post(f"{CAPSULAS}/{capsula['id']}/abrir", headers=yo)
    assert r.status_code == 409, r.text
    assert r.json()["racha"] == 0 and r.json()["objetivo"] == 7

    otro = nueva_cuenta(cliente)  # la RLS: la cápsula y el hábito de otro no existen para él
    assert cliente.post(f"{CAPSULAS}/{capsula['id']}/abrir", headers=otro).status_code == 404
    assert cliente.post(CAPSULAS, json=cuerpo, headers=otro).status_code == 404
    assert cliente.get(CAPSULAS, headers=otro).json() == []


def test_abrir_otra_vez_una_ya_abierta_descifra_el_mensaje(cliente: TestClient) -> None:
    r = cliente.post(
        "/api/v1/auth/login", json={"email": "usuario016@kaizen.test", "contrasena": DEMO}
    )
    if r.status_code != 200:
        pytest.skip("los datos sintéticos no traen a usuario016")
    yo = {"Authorization": f"Bearer {r.json()['token_acceso']}"} | ZONA
    abiertas = cliente.get(CAPSULAS, params={"estado": "abierta"}, headers=yo).json()
    if not abiertas:
        pytest.skip("usuario016 no tiene cápsulas abiertas")
    r = cliente.post(f"{CAPSULAS}/{abiertas[0]['id']}/abrir", headers=yo)
    assert r.status_code == 200, r.text
    assert r.json()["mensaje"] and r.json()["abierta_en"]
