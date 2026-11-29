"""Administración del catálogo (contrato v1.9, §6.10): categorías, subcategorías y referencias."""

import uuid
from typing import Any

import pytest
from fastapi.testclient import TestClient

from conftest import RepoAdminFalso

ADMIN = "/api/v1/admin"
REFERENCIA = {
    "periodo": "semana",
    "unidad_base": "min",
    "optimo_desde": 150,
    "optimo_hasta": 300,
    "maximo": 600,
    "piso_bajada": None,
    "cita": "OMS 2020: 150–300 min/semana",
    "fuentes": "F11, F12",
    "url": "https://doi.org/10.1136/bjsports-2020-102955",
    "confianza": "alta",
    "nota": None,
}


def crear(cliente: TestClient, cabeceras: dict[str, str], nombre: str = "Música") -> Any:
    r = cliente.post(f"{ADMIN}/categorias", json={"nombre": nombre}, headers=cabeceras)
    assert r.status_code == 201, r.text
    return r.json()


def test_crear_categoria_y_subcategoria(
    cliente: TestClient, cabeceras_admin: dict[str, str], repo_admin: RepoAdminFalso
) -> None:
    cat = crear(cliente, cabeceras_admin, "  Música  ")
    assert (
        cat["nombre"] == "Música"
        and cat["activa"] is True
        and set(cat)
        == {
            "id",
            "nombre",
            "activa",
        }
    )
    cuerpo = {"nombre": "Tocar música", "sentido": "aumentar", "unidades": ["min", "canciones"]}
    r = cliente.post(
        f"{ADMIN}/categorias/{cat['id']}/subcategorias", json=cuerpo, headers=cabeceras_admin
    )
    assert r.status_code == 201, r.text
    sub = r.json()
    assert sub["nombre"] == "Tocar música" and sub["activa"] is True and sub["referencia"] is None
    assert [u["unidad"] for u in sub["unidades"]] == ["min", "canciones"]
    assert all(u["factor_a_base"] is None for u in sub["unidades"])  # sin conversión
    (arbol,) = cliente.get(f"{ADMIN}/categorias", headers=cabeceras_admin).json()
    assert arbol["activa"] is True and arbol["subcategorias"][0]["id"] == sub["id"]


def test_nombre_duplicado_es_409(cliente: TestClient, cabeceras_admin: dict[str, str]) -> None:
    crear(cliente, cabeceras_admin)
    r = cliente.post(f"{ADMIN}/categorias", json={"nombre": "música"}, headers=cabeceras_admin)
    assert r.status_code == 409 and r.json()["type"].endswith("/nombre-duplicado")


def test_desactivar_y_renombrar(
    cliente: TestClient, cabeceras_admin: dict[str, str], repo_admin: RepoAdminFalso
) -> None:
    cat = crear(cliente, cabeceras_admin)
    url = f"{ADMIN}/categorias/{cat['id']}"
    r = cliente.patch(url, json={"activa": False}, headers=cabeceras_admin)
    assert r.status_code == 200 and r.json()["activa"] is False
    r = cliente.patch(url, json={"nombre": "Arte"}, headers=cabeceras_admin)
    assert r.json() == {"id": cat["id"], "nombre": "Arte", "activa": False}
    (arbol,) = cliente.get(f"{ADMIN}/categorias", headers=cabeceras_admin).json()
    assert arbol["activa"] is False  # el admin sí ve las inactivas


def test_editar_subcategoria(cliente: TestClient, cabeceras_admin: dict[str, str]) -> None:
    cat = crear(cliente, cabeceras_admin)
    cuerpo = {"nombre": "Tocar", "sentido": "aumentar", "unidades": ["min"]}
    sub = cliente.post(
        f"{ADMIN}/categorias/{cat['id']}/subcategorias", json=cuerpo, headers=cabeceras_admin
    ).json()
    r = cliente.patch(
        f"{ADMIN}/subcategorias/{sub['id']}",
        json={"nombre": "Tocar un instrumento", "activa": False},
        headers=cabeceras_admin,
    )
    assert r.status_code == 200
    assert r.json()["nombre"] == "Tocar un instrumento" and r.json()["activa"] is False


@pytest.mark.parametrize(
    ("ruta", "metodo", "cuerpo"),
    [
        ("/categorias", "POST", {"nombre": "x"}),
        ("/categorias", "POST", {"nombre": "x" * 41}),
        ("/categorias", "POST", {"nombre": "Música", "color": "#fff"}),
        (f"/categorias/{uuid.uuid4()}", "PATCH", {}),
        (f"/categorias/{uuid.uuid4()}", "PATCH", {"clave": "otra"}),
        (f"/subcategorias/{uuid.uuid4()}", "PATCH", {"activa": "no"}),
        (
            f"/categorias/{uuid.uuid4()}/subcategorias",
            "POST",
            {"nombre": "Tocar", "sentido": "subir", "unidades": ["min"]},
        ),
        (
            f"/categorias/{uuid.uuid4()}/subcategorias",
            "POST",
            {"nombre": "Tocar", "sentido": "aumentar", "unidades": []},
        ),
        (
            f"/categorias/{uuid.uuid4()}/subcategorias",
            "POST",
            {"nombre": "Tocar", "sentido": "aumentar", "unidades": ["min", "MIN"]},
        ),
    ],
)
def test_cuerpos_invalidos_son_422(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    ruta: str,
    metodo: str,
    cuerpo: dict[str, object],
) -> None:
    r = cliente.request(metodo, ADMIN + ruta, json=cuerpo, headers=cabeceras_admin)
    assert r.status_code == 422, r.text


def test_inexistentes_son_404(cliente: TestClient, cabeceras_admin: dict[str, str]) -> None:
    falso = uuid.uuid4()
    pruebas = [
        ("PATCH", f"/categorias/{falso}", {"activa": False}),
        ("PATCH", f"/subcategorias/{falso}", {"activa": False}),
        ("PUT", f"/subcategorias/{falso}/referencia", REFERENCIA),
        (
            "POST",
            f"/categorias/{falso}/subcategorias",
            {"nombre": "Tocar", "sentido": "aumentar", "unidades": ["min"]},
        ),
    ]
    for metodo, ruta, cuerpo in pruebas:
        r = cliente.request(metodo, ADMIN + ruta, json=cuerpo, headers=cabeceras_admin)
        assert r.status_code == 404, (ruta, r.text)


def _subcategoria_con_minutos(repo_admin: RepoAdminFalso) -> uuid.UUID:
    sub = {
        "id": uuid.uuid4(),
        "clave": "aerobico",
        "nombre": "Aeróbico",
        "icono": "directions_bike",
        "sentido": "aumentar",
        "activa": True,
        "unidades": [
            {"unidad": "min", "factor_a_base": 1, "paso": 5, "minimo": 1, "maximo": 1440},
            {"unidad": "km", "factor_a_base": None, "paso": 0.5, "minimo": 0.5, "maximo": 200},
        ],
        "referencia": None,
    }
    repo_admin.arbol.append(
        {
            "id": uuid.uuid4(),
            "clave": "ejercicio",
            "nombre": "Ejercicio",
            "color": "#D9480F",
            "icono": "fitness_center",
            "activa": True,
            "subcategorias": [sub],
        }
    )
    return sub["id"]


def test_guardar_referencia(
    cliente: TestClient, cabeceras_admin: dict[str, str], repo_admin: RepoAdminFalso
) -> None:
    sub = _subcategoria_con_minutos(repo_admin)
    url = f"{ADMIN}/subcategorias/{sub}/referencia"
    r = cliente.put(url, json=REFERENCIA, headers=cabeceras_admin)
    assert r.status_code == 200, r.text
    assert r.json()["optimo_desde"] == 150 and r.json()["fuentes"] == "F11, F12"
    r = cliente.put(url, json=REFERENCIA | {"unidad_base": "km"}, headers=cabeceras_admin)
    assert r.status_code == 422  # km no tiene factor 1: lo rechaza la base (KZ011)


@pytest.mark.parametrize(
    "cambios",
    [
        {"optimo_desde": 400},  # desde > hasta
        {"maximo": 200},  # máximo < hasta
        {"piso_bajada": 301},
        {"fuentes": "F1"},
        {"fuentes": "OMS"},
        {"url": "http://inseguro.test"},
        {"confianza": "total"},
        {"periodo": "mes"},
        {"cita": "ab"},
        {"optimo_desde": -1},
    ],
)
def test_referencia_invalida_es_422(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    repo_admin: RepoAdminFalso,
    cambios: dict[str, object],
) -> None:
    sub = _subcategoria_con_minutos(repo_admin)
    r = cliente.put(
        f"{ADMIN}/subcategorias/{sub}/referencia",
        json=REFERENCIA | cambios,
        headers=cabeceras_admin,
    )
    assert r.status_code == 422, r.text


@pytest.mark.parametrize(
    ("metodo", "ruta"),
    [
        ("GET", "/categorias"),
        ("POST", "/categorias"),
        ("PATCH", f"/categorias/{uuid.uuid4()}"),
        ("POST", f"/categorias/{uuid.uuid4()}/subcategorias"),
        ("PATCH", f"/subcategorias/{uuid.uuid4()}"),
        ("PUT", f"/subcategorias/{uuid.uuid4()}/referencia"),
    ],
)
def test_un_usuario_normal_recibe_403(
    cliente: TestClient, cabeceras: dict[str, str], metodo: str, ruta: str
) -> None:
    cuerpos = {
        "/categorias": {"nombre": "Música"},
        "subcategorias": {"nombre": "Tocar", "sentido": "aumentar", "unidades": ["min"]},
        "referencia": REFERENCIA,
    }
    cuerpo = next((v for k, v in cuerpos.items() if ruta.endswith(k)), {"activa": False})
    r = cliente.request(
        metodo, ADMIN + ruta, json=cuerpo if metodo != "GET" else None, headers=cabeceras
    )
    assert r.status_code == 403, r.text
