"""Laboratorio contra el PostgreSQL local: hábitos activos del usuario con los nombres del ETL.

Se salta sin base: corre con KAIZEN_PRUEBAS_INTEGRACION=1 y el .env de desarrollo.
"""

import os
from uuid import UUID

import pytest
from fastapi.testclient import TestClient

pytestmark = pytest.mark.skipif(
    os.environ.get("KAIZEN_PRUEBAS_INTEGRACION") != "1",
    reason="sin base de datos local (KAIZEN_PRUEBAS_INTEGRACION=1 para correrla)",
)

DEMO = os.environ.get("KAIZEN_DEMO_PASSWORD", "KaizenDemo2026!")


def test_habitos_activos_solo_del_usuario() -> None:
    from kaizen.api.main import crear_app
    from kaizen.aplicacion.puertos import UsuarioActual
    from kaizen.config import Configuracion
    from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo, crear_pool
    from kaizen.infraestructura.postgres.repositorio_laboratorio import RepositorioLaboratorioPg

    with TestClient(crear_app()) as cliente:
        r = cliente.post(
            "/api/v1/auth/login", json={"email": "demo@kaizen.test", "contrasena": DEMO}
        )
        assert r.status_code == 200, r.text
        cuenta = r.json()["usuario"]
        token = {"Authorization": f"Bearer {r.json()['token_acceso']}"}
        activos = cliente.get("/api/v1/habitos", headers=token).json()

    pool = crear_pool(Configuracion())  # type: ignore[call-arg]
    try:
        repo = RepositorioLaboratorioPg(UnidadDeTrabajo(pool))
        demo = UsuarioActual(id=UUID(cuenta["id"]), region=cuenta["region"], rol="usuario")
        habitos = repo.habitos_activos(demo, "America/Mexico_City")
        assert {str(h.id) for h in habitos} == {h["id"] for h in activos if h["activo"]}
        assert [h.nombre for h in habitos] == sorted(h.nombre for h in habitos)
        assert all(h.categoria and h.subcategoria and h.subcategoria_clave for h in habitos)
        otro = UsuarioActual(id=UUID(int=1), region=demo.region, rol="usuario")
        assert repo.habitos_activos(otro, "UTC") == []  # la RLS no deja ver los del demo
    finally:
        pool.close()
