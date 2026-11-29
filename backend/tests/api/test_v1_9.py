"""v1.9 con los repositorios falsos: deshacer, eliminar y editar meta y frecuencia."""

import uuid
from datetime import date, timedelta
from typing import Any

from fastapi.testclient import TestClient

from conftest import RECOMENDACION, SUBCATEGORIA

HOY = date.today()
URL = "/api/v1/habitos"
HABITO: dict[str, Any] = {
    "nombre": "Caminar",
    "subcategoria_id": str(SUBCATEGORIA["id"]),
    "frecuencia": {"tipo": "diaria"},
    "meta": 30,
    "unidad": "min",
}


def nuevo(cliente: TestClient, cabeceras: dict[str, str], **cuerpo: Any) -> dict[str, Any]:
    r = cliente.post(URL, json=cuerpo or HABITO, headers=cabeceras)
    assert r.status_code == 201, r.text
    datos: dict[str, Any] = r.json()
    return datos


def marcar(cliente: TestClient, cabeceras: dict[str, str], habito_id: str, dia: date) -> str:
    registro_id = str(uuid.uuid4())
    cuerpo = {"id": registro_id, "habito_id": habito_id, "fecha": str(dia), "cumplido": True}
    assert cliente.post("/api/v1/registros", json=cuerpo, headers=cabeceras).status_code == 200
    return registro_id


# ---------------------------------------------------------------- deshacer


def test_deshacer_borra_y_es_idempotente(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    h = nuevo(cliente, cabeceras)["id"]
    marcar(cliente, cabeceras, h, HOY - timedelta(days=1))
    hoy = marcar(cliente, cabeceras, h, HOY)
    for _ in range(2):  # la segunda vez ya no existe: también 200
        r = cliente.delete(f"{URL}/{h}/registros/{hoy}", headers=cabeceras)
        assert r.status_code == 200, r.text
        assert r.json() == {"id": hoy, "racha_actual": 1}
    historial = cliente.get(
        f"{URL}/{h}/registros",
        params={"desde": str(HOY - timedelta(days=3)), "hasta": str(HOY)},
        headers=cabeceras,
    ).json()
    assert [x["fecha"] for x in historial] == [str(HOY - timedelta(days=1))]


def test_deshacer_en_habito_ajeno_da_404(
    cliente: TestClient, cabeceras: dict[str, str], cabeceras_admin: dict[str, str]
) -> None:
    h = nuevo(cliente, cabeceras)["id"]
    registro = marcar(cliente, cabeceras, h, HOY)
    r = cliente.delete(f"{URL}/{h}/registros/{registro}", headers=cabeceras_admin)
    assert r.status_code == 404


def test_lote_con_deshacer(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    h = nuevo(cliente, cabeceras)["id"]
    registro = str(uuid.uuid4())
    base = {"id": registro, "habito_id": h, "fecha": str(HOY)}
    lote = {
        "registros": [
            base | {"cumplido": True, "origen": "offline"},  # marcar...
            base | {"deshacer": True},  # ...y luego desmarcar, en ese orden
        ]
    }
    r = cliente.post("/api/v1/registros/lote", json=lote, headers=cabeceras)
    assert r.status_code == 200, r.text
    marcado, deshecho = r.json()["resultados"]
    assert (marcado["racha_actual"], deshecho["racha_actual"]) == (1, 0)
    assert deshecho == {"id": registro, "estado": "aceptado", "racha_actual": 0}  # sin "error"


def test_lote_sin_cumplido_y_sin_deshacer_da_422(
    cliente: TestClient, cabeceras: dict[str, str]
) -> None:
    h = nuevo(cliente, cabeceras)["id"]
    lote = {"registros": [{"id": str(uuid.uuid4()), "habito_id": h, "fecha": str(HOY)}]}
    assert cliente.post("/api/v1/registros/lote", json=lote, headers=cabeceras).status_code == 422


def test_post_registros_no_acepta_deshacer(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    h = nuevo(cliente, cabeceras)["id"]
    cuerpo = {"id": str(uuid.uuid4()), "habito_id": h, "fecha": str(HOY), "deshacer": True}
    assert cliente.post("/api/v1/registros", json=cuerpo, headers=cabeceras).status_code == 422


# ---------------------------------------------------------------- eliminar


def test_eliminar_habito(
    cliente: TestClient, cabeceras: dict[str, str], cabeceras_admin: dict[str, str]
) -> None:
    h = nuevo(cliente, cabeceras)["id"]
    assert cliente.delete(f"{URL}/{h}", headers=cabeceras_admin).status_code == 404  # ajeno
    r = cliente.delete(f"{URL}/{h}", headers=cabeceras)
    assert (r.status_code, r.content) == (204, b"")
    assert cliente.get(f"{URL}/{h}", headers=cabeceras).status_code == 404
    assert cliente.delete(f"{URL}/{h}", headers=cabeceras).status_code == 404


# ---------------------------------------------------------------- editar


def test_patch_meta_y_frecuencia(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    h = nuevo(cliente, cabeceras)
    cambio = {"meta": 40, "frecuencia": {"tipo": "n_por_semana", "veces_semana": 3}}
    r = cliente.patch(f"{URL}/{h['id']}", json=cambio, headers=cabeceras)
    assert r.status_code == 200, r.text
    assert (r.json()["meta"], r.json()["nivel"]) == (40, h["nivel"] + 1)
    assert r.json()["frecuencia"] == {
        "tipo": "n_por_semana",
        "dias_semana": None,
        "veces_semana": 3,
    }


def test_patch_meta_fuera_de_rango_da_422_en_meta(
    cliente: TestClient, cabeceras: dict[str, str]
) -> None:
    h = nuevo(cliente, cabeceras)["id"]
    r = cliente.patch(f"{URL}/{h}", json={"meta": 5000}, headers=cabeceras)
    assert (r.status_code, r.json()["errores"][0]["campo"]) == (422, "meta")


def test_recomendado_conserva_subcategoria_y_unidad(
    cliente: TestClient, cabeceras: dict[str, str]
) -> None:
    h = nuevo(cliente, cabeceras, recomendacion_id=str(RECOMENDACION["id"]))["id"]
    r = cliente.patch(
        f"{URL}/{h}",
        json={"subcategoria_id": str(SUBCATEGORIA["id"]), "unidad": "h"},
        headers=cabeceras,
    )
    assert (r.status_code, r.json()["type"].split("/")[-1]) == (409, "habito-recomendado")
    r = cliente.patch(
        f"{URL}/{h}", json={"meta": 45, "nombre": "Caminar diario"}, headers=cabeceras
    )
    assert r.status_code == 200  # la meta y el nombre sí se pueden cambiar
