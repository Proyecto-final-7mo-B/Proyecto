"""v1.9 contra el PostgreSQL local: sp_deshacer_checkin, sp_eliminar_habito y sp_cambiar_meta.

Se salta sin base: corre con KAIZEN_PRUEBAS_INTEGRACION=1 y el .env de desarrollo.
Los hábitos que crea se eliminan al final (v1.9 ya tiene DELETE).
"""

import os
import uuid
from collections.abc import Iterator
from datetime import date, timedelta
from typing import Any

import pytest
from fastapi.testclient import TestClient

pytestmark = pytest.mark.skipif(
    os.environ.get("KAIZEN_PRUEBAS_INTEGRACION") != "1",
    reason="sin base de datos local (KAIZEN_PRUEBAS_INTEGRACION=1 para correrla)",
)

DEMO = os.environ.get("KAIZEN_DEMO_PASSWORD", "KaizenDemo2026!")
ZONA = {"X-Zona-Horaria": "America/Mexico_City"}
URL = "/api/v1/habitos"
CAMINAR_RAPIDO = "e34965d9-e9ee-9413-31db-81d7be7fef64"


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


def cabeceras_de(cliente: TestClient, correo: str) -> dict[str, str]:
    r = cliente.post("/api/v1/auth/login", json={"email": correo, "contrasena": DEMO})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['token_acceso']}"} | ZONA


@pytest.fixture(scope="module")
def demo(cliente: TestClient) -> dict[str, str]:
    return cabeceras_de(cliente, "demo@kaizen.test")


@pytest.fixture(scope="module")
def admin(cliente: TestClient) -> dict[str, str]:
    return cabeceras_de(cliente, "admin@kaizen.test")


@pytest.fixture
def habito(cliente: TestClient, demo: dict[str, str]) -> Iterator[dict[str, Any]]:
    """Un hábito diario personalizado, creado hoy; se elimina al terminar."""
    arbol = cliente.get("/api/v1/categorias", headers=demo).json()
    sub = next(s for c in arbol for s in c["subcategorias"] if s["clave"] == "aerobico_moderado")
    cuerpo = {
        "nombre": "Prueba v1.9",
        "subcategoria_id": sub["id"],
        "frecuencia": {"tipo": "diaria"},
        "meta": 30,
        "unidad": "min",
    }
    r = cliente.post(URL, json=cuerpo, headers=demo)
    assert r.status_code == 201, r.text
    yield r.json()
    cliente.delete(f"{URL}/{r.json()['id']}", headers=demo)


def marcar(cliente: TestClient, demo: dict[str, str], habito_id: str, dia: date) -> str:
    registro_id = str(uuid.uuid4())
    cuerpo = {"id": registro_id, "habito_id": habito_id, "fecha": str(dia), "cumplido": True}
    r = cliente.post("/api/v1/registros", json=cuerpo, headers=demo)
    assert r.status_code == 200, r.text
    return registro_id


def test_deshacer_el_de_hoy(
    cliente: TestClient, demo: dict[str, str], admin: dict[str, str], habito: dict[str, Any]
) -> None:
    hoy = date.fromisoformat(habito["hoy"]["fecha"])
    marcar(cliente, demo, habito["id"], hoy - timedelta(days=1))  # ayer (se permite: creación − 1)
    registro = marcar(cliente, demo, habito["id"], hoy)
    url = f"{URL}/{habito['id']}/registros/{registro}"
    assert cliente.delete(url, headers=admin).status_code == 404  # hábito ajeno
    for _ in range(2):  # idempotente
        r = cliente.delete(url, headers=demo)
        assert r.status_code == 200, r.text
        assert r.json() == {"id": registro, "racha_actual": 1}  # hoy queda pendiente, no fallado
    historial = cliente.get(
        f"{URL}/{habito['id']}/registros",
        params={"desde": str(hoy - timedelta(days=2)), "hasta": str(hoy)},
        headers=demo,
    ).json()
    assert [x["fecha"] for x in historial] == [str(hoy - timedelta(days=1))]


def test_lote_con_deshacer(
    cliente: TestClient, demo: dict[str, str], habito: dict[str, Any]
) -> None:
    hoy = habito["hoy"]["fecha"]
    base = {"id": str(uuid.uuid4()), "habito_id": habito["id"], "fecha": hoy}
    lote = {
        "registros": [base | {"cumplido": True, "origen": "offline"}, base | {"deshacer": True}]
    }
    r = cliente.post("/api/v1/registros/lote", json=lote, headers=demo)
    assert r.status_code == 200, r.text
    assert [x["estado"] for x in r.json()["resultados"]] == ["aceptado", "aceptado"]
    assert "error" not in r.json()["resultados"][0]


def test_editar_meta_y_frecuencia(
    cliente: TestClient, demo: dict[str, str], habito: dict[str, Any]
) -> None:
    url = f"{URL}/{habito['id']}"
    r = cliente.patch(url, json={"meta": 5000}, headers=demo)
    assert (r.status_code, r.json()["errores"][0]["campo"]) == (422, "meta")
    r = cliente.patch(
        url,
        json={"meta": 35, "frecuencia": {"tipo": "n_por_semana", "veces_semana": 4}},
        headers=demo,
    )
    assert r.status_code == 200, r.text
    assert r.json()["meta"] == 35
    assert r.json()["frecuencia"]["veces_semana"] == 4
    # creado hoy: corrige el nivel de hoy en vez de abrir otro (no deja 2 escalones el mismo día)
    assert r.json()["nivel"] == habito["nivel"]


def test_recomendado_conserva_subcategoria_y_unidad(
    cliente: TestClient, demo: dict[str, str]
) -> None:
    r = cliente.post(URL, json={"recomendacion_id": CAMINAR_RAPIDO}, headers=demo)
    h = r.json()
    try:
        r = cliente.patch(f"{URL}/{h['id']}", json={"unidad": "h"}, headers=demo)
        assert (r.status_code, r.json()["type"].split("/")[-1]) == (409, "habito-recomendado")
        r = cliente.patch(
            f"{URL}/{h['id']}", json={"meta": 40, "nombre": "Caminar diario"}, headers=demo
        )
        assert (r.status_code, r.json()["meta"]) == (200, 40)
    finally:
        cliente.delete(f"{URL}/{h['id']}", headers=demo)


def test_eliminar_habito(cliente: TestClient, demo: dict[str, str], admin: dict[str, str]) -> None:
    h = cliente.post(URL, json={"recomendacion_id": CAMINAR_RAPIDO}, headers=demo).json()
    assert cliente.delete(f"{URL}/{h['id']}", headers=admin).status_code == 404  # ajeno
    r = cliente.delete(f"{URL}/{h['id']}", headers=demo)
    assert r.status_code == 204
    assert cliente.get(f"{URL}/{h['id']}", headers=demo).status_code == 404
