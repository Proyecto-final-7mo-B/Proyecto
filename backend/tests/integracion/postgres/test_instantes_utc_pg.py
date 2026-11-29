"""Los instantes salen en UTC con Z aunque la transacción use la zona del usuario (contrato §1).

Se salta sin base: corre con KAIZEN_PRUEBAS_INTEGRACION=1 y el .env de desarrollo.
"""

import os
from collections.abc import Iterator
from datetime import UTC, datetime
from typing import Any

import pytest
from fastapi.testclient import TestClient

pytestmark = pytest.mark.skipif(
    os.environ.get("KAIZEN_PRUEBAS_INTEGRACION") != "1",
    reason="sin base de datos local (KAIZEN_PRUEBAS_INTEGRACION=1 para correrla)",
)

DEMO = os.environ.get("KAIZEN_DEMO_PASSWORD", "KaizenDemo2026!")


@pytest.fixture(scope="module")
def cliente() -> Iterator[TestClient]:
    from kaizen.api.main import crear_app

    with TestClient(crear_app()) as c:
        yield c


def instantes(valor: Any, campo: str = "") -> Iterator[str]:
    """Todos los textos de campos que terminan en _en o se llaman fecha_registro."""
    if isinstance(valor, dict):
        for k, v in valor.items():
            yield from instantes(v, k)
    elif isinstance(valor, list):
        for v in valor:
            yield from instantes(v, campo)
    elif isinstance(valor, str) and (campo.endswith("_en") or campo == "fecha_registro"):
        yield valor


@pytest.mark.parametrize("zona", ["America/Mexico_City", "America/Argentina/Buenos_Aires"])
def test_instantes_en_utc_con_z(cliente: TestClient, zona: str) -> None:
    r = cliente.post("/api/v1/auth/login", json={"email": "demo@kaizen.test", "contrasena": DEMO})
    assert r.status_code == 200, r.text
    demo = {"Authorization": f"Bearer {r.json()['token_acceso']}", "X-Zona-Horaria": zona}
    vistos = []
    for ruta in ("/cuenta", "/escalera/sugerencias", "/logros", "/capsulas", "/habitos"):
        r = cliente.get(f"/api/v1{ruta}", headers=demo)
        assert r.status_code == 200, (ruta, r.text)
        vistos += list(instantes(r.json()))
    assert vistos
    for texto in vistos:
        assert texto.endswith("Z"), texto
        assert datetime.fromisoformat(texto).tzinfo == UTC
