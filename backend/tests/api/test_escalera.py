"""Escalera Kaizen (contrato v1.9, §6.6) con el repositorio falso."""

import uuid
from datetime import date
from uuid import UUID

from fastapi.testclient import TestClient

from conftest import RepoEscaleraFalso

SUGERENCIAS = "/api/v1/escalera/sugerencias"


def test_sugerencias_pendientes_solo_del_usuario(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_escalera: RepoEscaleraFalso,
    usuario_id: UUID,
) -> None:
    mia = repo_escalera.agregar(usuario_id)
    repo_escalera.agregar(usuario_id, estado="aceptada")  # ya resuelta: no sale
    repo_escalera.agregar(uuid.uuid4())  # de otro usuario: no sale
    r = cliente.get(SUGERENCIAS, headers=cabeceras)
    assert r.status_code == 200
    (s,) = r.json()
    assert s["id"] == str(mia["id"]) and s["habito_nombre"] == "Leer"
    assert s["tipo"] == "subir" and s["motivo"] == "cumplimiento_alto"
    assert s["meta_actual"] == 15 and s["meta_propuesta"] == 17
    assert s["cumplimiento_14d"] == 92.86 and s["cita"] == "Bavishi 2016"
    assert s["estado"] == "pendiente" and s["resuelta_en"] is None


def test_excede_maximo_sin_cumplimiento(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_escalera: RepoEscaleraFalso,
    usuario_id: UUID,
) -> None:
    repo_escalera.agregar(
        usuario_id, tipo="bajar", motivo="excede_maximo", meta_propuesta=9.0, cumplimiento_14d=None
    )
    (s,) = cliente.get(SUGERENCIAS, headers=cabeceras).json()
    assert s["motivo"] == "excede_maximo" and s["cumplimiento_14d"] is None


def test_aceptar_sube_de_nivel(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_escalera: RepoEscaleraFalso,
    usuario_id: UUID,
) -> None:
    s = repo_escalera.agregar(usuario_id)
    r = cliente.post(
        f"{SUGERENCIAS}/{s['id']}/respuesta", json={"aceptar": True}, headers=cabeceras
    )
    assert r.status_code == 200
    assert r.json() == {"estado": "aceptada", "nivel": 4, "meta_nueva": 17}
    assert cliente.get(SUGERENCIAS, headers=cabeceras).json() == []


def test_mantener_es_rechazar(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_escalera: RepoEscaleraFalso,
    usuario_id: UUID,
) -> None:
    s = repo_escalera.agregar(usuario_id)
    r = cliente.post(
        f"{SUGERENCIAS}/{s['id']}/respuesta", json={"aceptar": False}, headers=cabeceras
    )
    assert r.json() == {"estado": "rechazada", "nivel": None, "meta_nueva": None}


def test_responder_dos_veces_409(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_escalera: RepoEscaleraFalso,
    usuario_id: UUID,
) -> None:
    s = repo_escalera.agregar(usuario_id)
    url = f"{SUGERENCIAS}/{s['id']}/respuesta"
    cliente.post(url, json={"aceptar": True}, headers=cabeceras)
    r = cliente.post(url, json={"aceptar": True}, headers=cabeceras)
    assert r.status_code == 409
    assert r.json()["type"].endswith("/sugerencia-resuelta")


def test_sugerencia_de_otro_usuario_404(
    cliente: TestClient, cabeceras: dict[str, str], repo_escalera: RepoEscaleraFalso
) -> None:
    ajena = repo_escalera.agregar(uuid.uuid4())
    r = cliente.post(
        f"{SUGERENCIAS}/{ajena['id']}/respuesta", json={"aceptar": True}, headers=cabeceras
    )
    assert r.status_code == 404
    assert ajena["estado"] == "pendiente"


def test_respuesta_valida_el_cuerpo(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    url = f"{SUGERENCIAS}/{uuid.uuid4()}/respuesta"
    assert cliente.post(url, json={}, headers=cabeceras).status_code == 422
    assert cliente.post(url, json={"aceptar": "tal vez"}, headers=cabeceras).status_code == 422
    r = cliente.post(url, json={"aceptar": True, "meta": 99}, headers=cabeceras)
    assert r.status_code == 422  # no se puede mandar otra meta: solo la propuesta
    assert (
        cliente.post(
            f"{SUGERENCIAS}/x/respuesta", json={"aceptar": True}, headers=cabeceras
        ).status_code
        == 422
    )


def test_sin_token_401(cliente: TestClient) -> None:
    assert cliente.get(SUGERENCIAS).status_code == 401


def test_escalera_de_un_habito(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_escalera: RepoEscaleraFalso,
    usuario_id: UUID,
) -> None:
    habito_id = uuid.uuid4()
    repo_escalera.escaleras[(usuario_id, habito_id)] = {
        "habito_id": habito_id,
        "escalera_activa": True,
        "nivel_actual": 2,
        "meta_actual": 8.5,
        "unidad": "min",
        "niveles": [
            {"nivel": 1, "meta": 7.0, "desde": date(2026, 10, 3), "hasta": date(2026, 10, 18)},
            {"nivel": 2, "meta": 8.5, "desde": date(2026, 10, 18), "hasta": None},
        ],
        "sugerencia_pendiente": {
            "id": uuid.uuid4(),
            "tipo": "subir",
            "motivo": "cumplimiento_alto",
            "meta_propuesta": 10.0,
            "cumplimiento_14d": 92.0,
        },
        "evaluacion": {"zona": "bajo", "sentido": "aumentar", "paso": 1.0},
        "historial": [
            {
                "fecha": date(2026, 10, 18),
                "tipo": "subir",
                "motivo": "cumplimiento_alto",
                "de": 7.0,
                "a": 8.5,
                "estado": "aceptada",
            }
        ],
    }
    r = cliente.get(f"/api/v1/habitos/{habito_id}/escalera", headers=cabeceras)
    assert r.status_code == 200, r.text
    e = r.json()
    assert e["nivel_actual"] == 2 and e["niveles"][1]["hasta"] is None
    assert e["niveles"][0]["desde"] == "2026-10-03"
    assert e["sugerencia_pendiente"]["meta_propuesta"] == 10
    assert e["evaluacion"]["zona"] == "bajo"
    assert e["historial"][0] == {
        "fecha": "2026-10-18",
        "tipo": "subir",
        "motivo": "cumplimiento_alto",
        "de": 7,
        "a": 8.5,
        "estado": "aceptada",
    }


def test_escalera_de_habito_ajeno_404(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    r = cliente.get(f"/api/v1/habitos/{uuid.uuid4()}/escalera", headers=cabeceras)
    assert r.status_code == 404
    assert r.json()["type"].endswith("/no-encontrado")
