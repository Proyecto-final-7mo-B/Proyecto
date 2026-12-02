"""GET /admin/cluster: el estado del clúster de Patroni (contrato v1.10, §6.10)."""

from datetime import timedelta
from typing import Any

import pytest
from fastapi.testclient import TestClient

from conftest import FuenteClusterFalsa, Reloj

CLUSTER = "/api/v1/admin/cluster"


def miembro(nombre: str, rol: str, estado: str, **extra: Any) -> dict[str, Any]:
    """Un miembro como lo manda Patroni, con sus direcciones internas."""
    n = nombre[-1]
    return {
        "name": nombre,
        "role": rol,
        "state": estado,
        "timeline": 11,
        "host": f"10.10.0.{n}",
        "port": 5432,
        "api_url": f"https://10.10.0.{n}:8008/patroni",
        **extra,
    }


def patroni(*miembros: dict[str, Any]) -> dict[str, Any]:
    return {"scope": "kaizen", "members": list(miembros)}


SANO = patroni(
    miembro("nodo2", "leader", "running"),
    miembro("nodo1", "sync_standby", "streaming", lag=0),
    miembro("nodo3", "replica", "streaming", lag=2048),
)


def test_admin_ve_el_cluster_traducido(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    fuente_cluster: FuenteClusterFalsa,
    reloj: Reloj,
) -> None:
    fuente_cluster.respuesta = SANO
    r = cliente.get(CLUSTER, headers=cabeceras_admin)
    assert r.status_code == 200, r.text
    cuerpo = r.json()
    assert cuerpo == {
        "scope": "kaizen",
        "en_linea": 3,
        "total": 3,
        "primario": "nodo2",
        "nodos": [
            {
                "nombre": "nodo1",
                "rol": "sincrona",
                "estado": "streaming",
                "timeline": 11,
                "retraso_bytes": 0,
            },
            {
                "nombre": "nodo2",
                "rol": "primario",
                "estado": "running",
                "timeline": 11,
                "retraso_bytes": None,
            },
            {
                "nombre": "nodo3",
                "rol": "replica",
                "estado": "streaming",
                "timeline": 11,
                "retraso_bytes": 2048,
            },
        ],
        "consultado_en": cuerpo["consultado_en"],
    }
    assert cuerpo["consultado_en"].endswith("Z")
    assert cuerpo["consultado_en"][:19] == reloj.ahora.isoformat()[:19]


def test_nunca_manda_direcciones_internas(
    cliente: TestClient, cabeceras_admin: dict[str, str], fuente_cluster: FuenteClusterFalsa
) -> None:
    fuente_cluster.respuesta = SANO
    texto = cliente.get(CLUSTER, headers=cabeceras_admin).text
    for prohibido in ("host", "api_url", "port", "10.10.0.", "8008"):
        assert prohibido not in texto


def test_sin_patroni_es_503(
    cliente: TestClient, cabeceras_admin: dict[str, str], fuente_cluster: FuenteClusterFalsa
) -> None:
    fuente_cluster.respuesta = None  # ningún nodo respondió (o no hay KAIZEN_PATRONI_URLS)
    r = cliente.get(CLUSTER, headers=cabeceras_admin)
    assert r.status_code == 503 and r.json()["type"].endswith("/servicio-no-disponible")


def test_usuario_normal_403_y_sin_token_401(
    cliente: TestClient, cabeceras: dict[str, str], fuente_cluster: FuenteClusterFalsa
) -> None:
    fuente_cluster.respuesta = SANO
    assert cliente.get(CLUSTER, headers=cabeceras).status_code == 403
    assert cliente.get(CLUSTER).status_code == 401
    assert fuente_cluster.consultas == 0  # ni siquiera se le pregunta a Patroni


def test_cache_de_10_segundos(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    fuente_cluster: FuenteClusterFalsa,
    reloj: Reloj,
) -> None:
    fuente_cluster.respuesta = SANO
    primera = cliente.get(CLUSTER, headers=cabeceras_admin).json()
    reloj.ahora += timedelta(seconds=9)
    fuente_cluster.respuesta = patroni(miembro("nodo1", "leader", "running"))
    assert cliente.get(CLUSTER, headers=cabeceras_admin).json() == primera  # del caché
    assert fuente_cluster.consultas == 1

    reloj.ahora += timedelta(seconds=2)  # ya pasaron 11 s
    nueva = cliente.get(CLUSTER, headers=cabeceras_admin).json()
    assert fuente_cluster.consultas == 2
    assert nueva["primario"] == "nodo1" and nueva["consultado_en"] != primera["consultado_en"]


def test_en_pleno_failover_y_con_un_nodo_caido(
    cliente: TestClient, cabeceras_admin: dict[str, str], fuente_cluster: FuenteClusterFalsa
) -> None:
    fuente_cluster.respuesta = patroni(
        miembro("nodo1", "replica", "streaming", lag="unknown"),
        miembro("nodo2", "replica", "stopped"),
        {"name": "nodo3", "role": "replica", "state": "starting"},  # sin timeline ni lag
    )
    cuerpo = cliente.get(CLUSTER, headers=cabeceras_admin).json()
    assert cuerpo["primario"] is None
    assert cuerpo["en_linea"] == 1 and cuerpo["total"] == 3
    por_nombre = {n["nombre"]: n for n in cuerpo["nodos"]}
    assert por_nombre["nodo1"]["retraso_bytes"] is None  # "unknown"
    assert por_nombre["nodo2"]["estado"] == "stopped"
    assert por_nombre["nodo3"]["timeline"] is None and por_nombre["nodo3"]["retraso_bytes"] is None


@pytest.mark.parametrize("rol", ["replica", "standby_leader", "otro"])
def test_cualquier_otro_rol_es_replica(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    fuente_cluster: FuenteClusterFalsa,
    rol: str,
) -> None:
    fuente_cluster.respuesta = patroni(miembro("nodo1", rol, "streaming", lag=0))
    (nodo,) = cliente.get(CLUSTER, headers=cabeceras_admin).json()["nodos"]
    assert nodo["rol"] == "replica"
