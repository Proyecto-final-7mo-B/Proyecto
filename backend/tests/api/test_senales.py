"""Señales de ánimo y energía (contrato v1.9, §6.8) con el repositorio falso."""

from datetime import UTC, date, datetime, timedelta
from uuid import UUID

import pytest
from fastapi.testclient import TestClient

from conftest import Reloj, RepoSenalesFalso

SENALES = "/api/v1/senales"
# 29-nov 03:00 UTC = 28-nov 21:00 en la Ciudad de México
AHORA = datetime(2026, 11, 29, 3, tzinfo=UTC)


@pytest.fixture(autouse=True)
def _reloj_fijo(reloj: Reloj) -> None:
    reloj.ahora = AHORA


@pytest.fixture
def con_consentimiento(repo_senales: RepoSenalesFalso, usuario_id: UUID) -> RepoSenalesFalso:
    repo_senales.con_consentimiento.add(usuario_id)
    return repo_senales


def test_guarda_y_reemplaza_la_del_mismo_dia(
    cliente: TestClient, cabeceras: dict[str, str], con_consentimiento: RepoSenalesFalso
) -> None:
    r = cliente.post(
        SENALES, json={"fecha": "2026-11-28", "animo": 4, "energia": 3}, headers=cabeceras
    )
    assert r.status_code == 200
    assert r.json() == {"fecha": "2026-11-28", "animo": 4, "energia": 3}
    r = cliente.post(
        SENALES, json={"fecha": "2026-11-28", "animo": 2, "energia": 5}, headers=cabeceras
    )
    assert r.status_code == 200
    assert len(con_consentimiento.senales) == 1
    r = cliente.get(
        SENALES, params={"desde": "2026-11-01", "hasta": "2026-11-30"}, headers=cabeceras
    )
    assert r.json() == [{"fecha": "2026-11-28", "animo": 2, "energia": 5}]


def test_sin_consentimiento_es_403(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    r = cliente.post(
        SENALES, json={"fecha": "2026-11-28", "animo": 4, "energia": 3}, headers=cabeceras
    )
    assert r.status_code == 403
    assert r.json()["type"].endswith("/consentimiento-requerido")


def test_dia_futuro_en_la_zona_del_usuario(
    cliente: TestClient, cabeceras: dict[str, str], con_consentimiento: RepoSenalesFalso
) -> None:
    cuerpo = {"fecha": "2026-11-29", "animo": 4, "energia": 3}
    r = cliente.post(
        SENALES, json=cuerpo, headers=cabeceras | {"X-Zona-Horaria": "America/Mexico_City"}
    )
    assert r.status_code == 422  # en México todavía es 28
    assert r.json()["type"].endswith("/fecha-fuera-de-rango")
    r = cliente.post(SENALES, json=cuerpo, headers=cabeceras | {"X-Zona-Horaria": "UTC"})
    assert r.status_code == 200  # en UTC ya es 29


@pytest.mark.parametrize(
    "cuerpo",
    [
        {"fecha": "2026-11-28", "animo": 0, "energia": 3},
        {"fecha": "2026-11-28", "animo": 6, "energia": 3},
        {"fecha": "2026-11-28", "animo": 4, "energia": 3.5},
        {"fecha": "2026-11-28", "animo": "4", "energia": 3},
        {"fecha": "2026-11-28", "animo": True, "energia": 3},
        {"fecha": "2026-11-28", "animo": 4},
        {"fecha": "28/11/2026", "animo": 4, "energia": 3},
        {"fecha": "2026-11-28", "animo": 4, "energia": 3, "nota": "extra"},
    ],
)
def test_cuerpo_invalido_es_422(
    cliente: TestClient,
    cabeceras: dict[str, str],
    con_consentimiento: RepoSenalesFalso,
    cuerpo: dict[str, object],
) -> None:
    r = cliente.post(SENALES, json=cuerpo, headers=cabeceras)
    assert r.status_code == 422
    assert not con_consentimiento.senales


def test_consulta_ordenada_y_solo_del_usuario(
    cliente: TestClient,
    cabeceras: dict[str, str],
    con_consentimiento: RepoSenalesFalso,
    usuario_id: UUID,
) -> None:
    otro = UUID(int=7)
    for dia, dueno in ((26, usuario_id), (24, usuario_id), (25, otro), (2, usuario_id)):
        senal = {"fecha": date(2026, 11, dia), "animo": 3, "energia": 3}
        con_consentimiento.senales[(dueno, date(2026, 11, dia))] = senal
    r = cliente.get(
        SENALES, params={"desde": "2026-11-20", "hasta": "2026-11-28"}, headers=cabeceras
    )
    assert r.status_code == 200
    assert [s["fecha"] for s in r.json()] == ["2026-11-24", "2026-11-26"]


def test_consulta_vacia_es_lista(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    r = cliente.get(
        SENALES, params={"desde": "2026-11-20", "hasta": "2026-11-28"}, headers=cabeceras
    )
    assert r.status_code == 200 and r.json() == []


def test_rango_de_366_dias_si_y_367_no(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    hasta = date(2026, 11, 28)
    desde = hasta - timedelta(days=365)  # 366 días contando los dos extremos
    params = {"desde": desde.isoformat(), "hasta": hasta.isoformat()}
    assert cliente.get(SENALES, params=params, headers=cabeceras).status_code == 200
    params["desde"] = (desde - timedelta(days=1)).isoformat()
    r = cliente.get(SENALES, params=params, headers=cabeceras)
    assert r.status_code == 422
    assert r.json()["errores"][0]["campo"] == "hasta"


def test_desde_despues_de_hasta_es_422(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    params = {"desde": "2026-11-28", "hasta": "2026-11-20"}
    r = cliente.get(SENALES, params=params, headers=cabeceras)
    assert r.status_code == 422
    assert r.json()["errores"][0]["campo"] == "desde"


def test_faltan_desde_y_hasta(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    assert cliente.get(SENALES, headers=cabeceras).status_code == 422


def test_sin_token_es_401(cliente: TestClient) -> None:
    assert (
        cliente.get(SENALES, params={"desde": "2026-11-20", "hasta": "2026-11-28"}).status_code
        == 401
    )
    assert (
        cliente.post(SENALES, json={"fecha": "2026-11-28", "animo": 4, "energia": 3}).status_code
        == 401
    )
