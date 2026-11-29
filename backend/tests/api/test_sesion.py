"""POST /auth/renovar y /auth/salir con el repositorio falso (contrato §2.1 y §6.1)."""

from dataclasses import replace
from typing import Any

from fastapi.testclient import TestClient

from conftest import CLAVE, RepoFalso
from kaizen.infraestructura.seguridad.tokens import EmisorTokens

RENOVAR = "/api/v1/auth/renovar"
SALIR = "/api/v1/auth/salir"


def login(cliente: TestClient, repo: RepoFalso) -> dict[str, Any]:
    repo.agregar("demo@kaizen.test", nombre="Daniela")
    r = cliente.post("/api/v1/auth/login", json={"email": "demo@kaizen.test", "contrasena": CLAVE})
    assert r.status_code == 200
    datos: dict[str, Any] = r.json()
    return datos


def test_renovar_entrega_un_par_nuevo(cliente: TestClient, repo: RepoFalso) -> None:
    viejo = login(cliente, repo)
    r = cliente.post(RENOVAR, json={"token_renovacion": viejo["token_renovacion"]})
    assert r.status_code == 200, r.text
    assert r.headers["cache-control"] == "no-store"
    nuevo = r.json()
    assert nuevo["token_renovacion"] != viejo["token_renovacion"]
    assert nuevo["usuario"]["nombre"] == "Daniela"
    # el token de acceso nuevo sirve
    cabecera = {"Authorization": f"Bearer {nuevo['token_acceso']}"}
    assert cliente.get("/api/v1/habitos", headers=cabecera).status_code == 200
    # y el nuevo de renovación también se puede rotar (misma familia)
    r = cliente.post(RENOVAR, json={"token_renovacion": nuevo["token_renovacion"]})
    assert r.status_code == 200


def test_reusar_un_token_rotado_cierra_toda_la_familia(
    cliente: TestClient, repo: RepoFalso
) -> None:
    viejo = login(cliente, repo)["token_renovacion"]
    nuevo = cliente.post(RENOVAR, json={"token_renovacion": viejo}).json()["token_renovacion"]
    r = cliente.post(RENOVAR, json={"token_renovacion": viejo})  # alguien lo copió
    assert (r.status_code, r.json()["type"].split("/")[-1]) == (401, "token-reutilizado")
    # el bueno también quedó revocado: hay que volver a entrar
    r = cliente.post(RENOVAR, json={"token_renovacion": nuevo})
    assert r.json()["type"].endswith("/token-invalido")
    assert any(accion == "auth.reutilizado" for _, accion, _ in repo.bitacora)


def test_dos_renovaciones_a_la_vez(cliente: TestClient, repo: RepoFalso) -> None:
    token = login(cliente, repo)["token_renovacion"]
    repo.perder_carrera = True  # otra petición lo rotó entre la búsqueda y el UPDATE
    r = cliente.post(RENOVAR, json={"token_renovacion": token})
    assert r.json()["type"].endswith("/token-reutilizado")


def test_renovar_rechaza_tokens_malos(
    cliente: TestClient, repo: RepoFalso, emisor: EmisorTokens
) -> None:
    datos = login(cliente, repo)
    casos = [
        datos["token_acceso"],  # uno de acceso no sirve para renovar
        datos["token_renovacion"][:-3] + "abc",  # firma alterada
        emisor.emitir_par(datos["usuario"]["id"], "MX-NORTE", "usuario").renovacion,  # sin fila
    ]
    for token in casos:
        r = cliente.post(RENOVAR, json={"token_renovacion": token})
        assert (r.status_code, r.json()["type"].split("/")[-1]) == (401, "token-invalido")
    assert cliente.post(RENOVAR, json={"token_renovacion": "corto"}).status_code == 422


def test_renovar_con_cuenta_suspendida_da_403(cliente: TestClient, repo: RepoFalso) -> None:
    datos = login(cliente, repo)
    for k, c in repo.cuentas.items():
        repo.cuentas[k] = replace(c, suspendida=True)
    r = cliente.post(RENOVAR, json={"token_renovacion": datos["token_renovacion"]})
    assert (r.status_code, r.json()["type"].split("/")[-1]) == (403, "cuenta-suspendida")


def test_salir_revoca_la_sesion(cliente: TestClient, repo: RepoFalso) -> None:
    datos = login(cliente, repo)
    cabecera = {"Authorization": f"Bearer {datos['token_acceso']}"}
    cuerpo = {"token_renovacion": datos["token_renovacion"]}
    r = cliente.post(SALIR, json=cuerpo, headers=cabecera)
    assert r.status_code == 204
    assert cliente.post(SALIR, json=cuerpo, headers=cabecera).status_code == 204  # repetir no falla
    r = cliente.post(RENOVAR, json=cuerpo)
    assert r.json()["type"].endswith("/token-invalido")


def test_salir_pide_token_de_acceso_del_mismo_usuario(
    cliente: TestClient, repo: RepoFalso, cabeceras: dict[str, str]
) -> None:
    datos = login(cliente, repo)
    cuerpo = {"token_renovacion": datos["token_renovacion"]}
    assert cliente.post(SALIR, json=cuerpo).status_code == 401  # sin token de acceso
    assert cliente.post(SALIR, json=cuerpo, headers=cabeceras).status_code == 401  # de otro
