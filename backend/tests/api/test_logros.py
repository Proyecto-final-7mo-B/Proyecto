"""GET /logros (contrato v1.9, §6.13) con el repositorio falso."""

import uuid
from datetime import UTC, datetime
from uuid import UUID

from fastapi.testclient import TestClient

from conftest import RepoLogrosFalso

LOGROS = "/api/v1/logros"


def fila(clave: str, **cambios: object) -> dict[str, object]:
    return {
        "clave": clave,
        "nombre": "Hábito formado",
        "descripcion": "Llega a 66 días seguidos",
        "icono": "workspace_premium",
        "tipo": "racha",
        "objetivo": 66,
        "progreso": 59,
        "obtenido": False,
        "obtenido_en": None,
        "habito": None,
        "porque": "Mediana de los estudios (no 21 días)",
        "fuentes": "F01, F02",
    } | cambios


def test_logros_en_su_orden_con_el_habito(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_logros: RepoLogrosFalso,
    usuario_id: UUID,
) -> None:
    habito = {"id": uuid.uuid4(), "nombre": "Leer"}
    repo_logros.por_usuario[usuario_id] = [
        fila(
            "racha_7",
            objetivo=7,
            progreso=7,
            obtenido=True,
            obtenido_en=datetime(2026, 11, 20, 18, 4, 5, tzinfo=UTC),
            habito=habito,
        ),
        fila("habito_formado"),
        fila("capsula_abierta", tipo="evento", objetivo=1, progreso=0, porque=None, fuentes=None),
    ]
    r = cliente.get(LOGROS, headers=cabeceras)
    assert r.status_code == 200
    siete, formado, capsula = r.json()
    assert [siete["clave"], formado["clave"], capsula["clave"]] == [
        "racha_7",
        "habito_formado",
        "capsula_abierta",
    ]
    assert siete["obtenido"] is True and siete["obtenido_en"] == "2026-11-20T18:04:05Z"
    assert siete["habito"] == {"id": str(habito["id"]), "nombre": "Leer"}
    assert formado["progreso"] == 59 and formado["habito"] is None
    assert capsula["porque"] is None and capsula["tipo"] == "evento"


def test_sin_token_es_401(cliente: TestClient) -> None:
    assert cliente.get(LOGROS).status_code == 401
