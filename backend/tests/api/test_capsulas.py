"""Cápsulas del tiempo (contrato v1.9, §6.9) con el repositorio falso y el cifrado real."""

import uuid
from uuid import UUID

import pytest
from fastapi.testclient import TestClient

from conftest import RepoCapsulasFalso

CAPSULAS = "/api/v1/capsulas"


def sellar(
    cliente: TestClient, cabeceras: dict[str, str], habito_id: UUID, **cambios: object
) -> dict[str, object]:
    cuerpo = {
        "habito_id": str(habito_id),
        "mensaje": "Lo lograste 💪",
        "racha_objetivo": 7,
        "tiene_foto": True,
    } | cambios
    r = cliente.post(CAPSULAS, json=cuerpo, headers=cabeceras)
    assert r.status_code == 201, r.text
    datos: dict[str, object] = r.json()
    return datos


def test_crear_cifra_y_no_devuelve_el_mensaje(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_capsulas: RepoCapsulasFalso,
    usuario_id: UUID,
) -> None:
    habito = repo_capsulas.habito(usuario_id)
    c = sellar(cliente, cabeceras, habito)
    assert "mensaje" not in c
    assert c["habito_nombre"] == "Tomar agua" and c["racha_objetivo"] == 7
    assert c["estado"] == "sellada" and c["progreso"] == 0 and c["se_puede_abrir"] is False
    assert c["tiene_foto"] is True and c["abierta_en"] is None
    guardado = repo_capsulas.cifrados[UUID(str(c["id"]))]
    assert b"Lo lograste" not in guardado  # en la base solo hay bytes cifrados
    assert len(guardado) == 12 + len("Lo lograste 💪".encode()) + 16  # nonce ‖ cifrado ‖ tag


def test_abrir_antes_de_tiempo_es_409_con_la_racha(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_capsulas: RepoCapsulasFalso,
    usuario_id: UUID,
) -> None:
    habito = repo_capsulas.habito(usuario_id)
    c = sellar(cliente, cabeceras, habito, racha_objetivo=30)
    repo_capsulas.rachas[habito] = 9
    r = cliente.post(f"{CAPSULAS}/{c['id']}/abrir", headers=cabeceras)
    assert r.status_code == 409
    cuerpo = r.json()
    assert cuerpo["type"].endswith("/capsula-sellada")
    assert cuerpo["racha"] == 9 and cuerpo["objetivo"] == 30 and cuerpo["detail"] == "Racha 9 de 30"


def test_abrir_al_llegar_y_otra_vez(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_capsulas: RepoCapsulasFalso,
    usuario_id: UUID,
) -> None:
    habito = repo_capsulas.habito(usuario_id)
    c = sellar(cliente, cabeceras, habito)
    repo_capsulas.rachas[habito] = 7
    (lista,) = cliente.get(CAPSULAS, headers=cabeceras).json()
    assert lista["se_puede_abrir"] is True
    r = cliente.post(f"{CAPSULAS}/{c['id']}/abrir", headers=cabeceras)
    assert r.status_code == 200
    assert r.json()["id"] == c["id"] and r.json()["mensaje"] == "Lo lograste 💪"
    assert r.json()["abierta_en"]
    otra = cliente.post(f"{CAPSULAS}/{c['id']}/abrir", headers=cabeceras)
    assert otra.status_code == 200 and otra.json() == r.json()  # ya abierta: el mismo mensaje


def test_listar_por_estado_y_solo_las_mias(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_capsulas: RepoCapsulasFalso,
    usuario_id: UUID,
) -> None:
    habito = repo_capsulas.habito(usuario_id)
    primera = sellar(cliente, cabeceras, habito)
    segunda = sellar(cliente, cabeceras, habito, racha_objetivo=66)
    repo_capsulas.rachas[habito] = 7
    cliente.post(f"{CAPSULAS}/{primera['id']}/abrir", headers=cabeceras)
    ajeno = repo_capsulas.habito(uuid.uuid4())
    repo_capsulas.capsulas[uuid.uuid4()] = dict(
        next(iter(repo_capsulas.capsulas.values())), usuario_id=uuid.uuid4(), habito_id=ajeno
    )
    todas = cliente.get(CAPSULAS, headers=cabeceras).json()
    assert [c["id"] for c in todas] == [segunda["id"], primera["id"]]  # la más nueva primero
    selladas = cliente.get(CAPSULAS, params={"estado": "sellada"}, headers=cabeceras).json()
    assert [c["id"] for c in selladas] == [segunda["id"]]
    abiertas = cliente.get(CAPSULAS, params={"estado": "abierta"}, headers=cabeceras).json()
    assert [c["id"] for c in abiertas] == [primera["id"]]
    assert all("mensaje" not in c for c in todas)
    assert cliente.get(CAPSULAS, params={"estado": "rota"}, headers=cabeceras).status_code == 422


def test_habito_ajeno_o_inexistente_es_404(
    cliente: TestClient, cabeceras: dict[str, str], repo_capsulas: RepoCapsulasFalso
) -> None:
    for habito in (repo_capsulas.habito(uuid.uuid4()), uuid.uuid4()):
        cuerpo = {"habito_id": str(habito), "mensaje": "hola", "racha_objetivo": 7}
        assert cliente.post(CAPSULAS, json=cuerpo, headers=cabeceras).status_code == 404


def test_habito_archivado_es_409(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_capsulas: RepoCapsulasFalso,
    usuario_id: UUID,
) -> None:
    habito = repo_capsulas.habito(usuario_id, activo=False)
    cuerpo = {"habito_id": str(habito), "mensaje": "hola", "racha_objetivo": 7}
    r = cliente.post(CAPSULAS, json=cuerpo, headers=cabeceras)
    assert r.status_code == 409 and r.json()["type"].endswith("/habito-archivado")


def test_abrir_ajena_o_inexistente_es_404(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_capsulas: RepoCapsulasFalso,
    usuario_id: UUID,
) -> None:
    c = sellar(cliente, cabeceras, repo_capsulas.habito(usuario_id))
    repo_capsulas.capsulas[UUID(str(c["id"]))]["usuario_id"] = uuid.uuid4()
    assert cliente.post(f"{CAPSULAS}/{c['id']}/abrir", headers=cabeceras).status_code == 404
    assert cliente.post(f"{CAPSULAS}/{uuid.uuid4()}/abrir", headers=cabeceras).status_code == 404


@pytest.mark.parametrize(
    ("cambios", "campo"),
    [
        ({"racha_objetivo": 21}, "racha_objetivo"),
        ({"racha_objetivo": 0}, "racha_objetivo"),
        ({"mensaje": ""}, "mensaje"),
        ({"mensaje": "😀" * 1025}, "mensaje"),  # 4,100 bytes aunque sean 1,025 caracteres
        ({"otro": 1}, "otro"),
    ],
)
def test_cuerpo_invalido_es_422(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_capsulas: RepoCapsulasFalso,
    usuario_id: UUID,
    cambios: dict[str, object],
    campo: str,
) -> None:
    cuerpo = {
        "habito_id": str(repo_capsulas.habito(usuario_id)),
        "mensaje": "hola",
        "racha_objetivo": 7,
    } | cambios
    r = cliente.post(CAPSULAS, json=cuerpo, headers=cabeceras)
    assert r.status_code == 422
    assert r.json()["errores"][0]["campo"] == campo
    assert not repo_capsulas.capsulas


def test_mensaje_de_4096_bytes_si_cabe(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_capsulas: RepoCapsulasFalso,
    usuario_id: UUID,
) -> None:
    sellar(cliente, cabeceras, repo_capsulas.habito(usuario_id), mensaje="😀" * 1024)


def test_sin_token_es_401(cliente: TestClient) -> None:
    assert cliente.get(CAPSULAS).status_code == 401
    assert cliente.post(f"{CAPSULAS}/{uuid.uuid4()}/abrir").status_code == 401
