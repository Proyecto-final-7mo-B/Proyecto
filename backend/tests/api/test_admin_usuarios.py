"""Administración: usuarios y métricas (contrato v1.9, §6.10) y /salud/listo. El clúster, en
test_admin_cluster.py."""

import uuid

import pytest
from fastapi.testclient import TestClient

from conftest import FuenteAnaliticaFalsa, RepoAdminFalso
from kaizen.api.main import Servicios, construir_app
from kaizen.infraestructura.seguridad.tokens import EmisorTokens

USUARIOS = "/api/v1/admin/usuarios"


def test_lista_paginada_y_enmascarada(
    cliente: TestClient, cabeceras_admin: dict[str, str], repo_admin: RepoAdminFalso
) -> None:
    for _ in range(3):
        repo_admin.agregar()
    r = cliente.get(USUARIOS, params={"pagina": 2, "por_pagina": 2}, headers=cabeceras_admin)
    assert r.status_code == 200
    pagina = r.json()
    assert pagina["pagina"] == 2 and pagina["por_pagina"] == 2 and pagina["total"] == 3
    (u,) = pagina["elementos"]
    assert u["nombre_mascara"] == "D******" and u["email_mascara"] == "d***@***.test"
    assert "email" not in u and "nombre" not in u


def test_filtros_y_correo_exacto_por_hmac(
    cliente: TestClient, cabeceras_admin: dict[str, str], repo_admin: RepoAdminFalso
) -> None:
    buscado = repo_admin.agregar("Daniela@Kaizen.test", region="LATAM", pais="AR")
    repo_admin.agregar("otra@kaizen.test", suspendido=True)
    params = {"email": " daniela@kaizen.test ", "region": "LATAM", "rol": "usuario"}
    r = cliente.get(USUARIOS, params=params, headers=cabeceras_admin)
    assert [u["id"] for u in r.json()["elementos"]] == [str(buscado["id"])]
    filtro = repo_admin.filtros[-1]
    assert filtro.email_hmac and "daniela" not in filtro.email_hmac  # nunca viaja el correo
    r = cliente.get(USUARIOS, params={"suspendido": "true"}, headers=cabeceras_admin)
    assert r.json()["total"] == 1
    r = cliente.get(USUARIOS, params={"email": "dan"}, headers=cabeceras_admin)
    assert r.json()["total"] == 0  # no hay búsqueda parcial


@pytest.mark.parametrize(
    "params",
    [{"region": "EU"}, {"rol": "dba"}, {"pagina": 0}, {"por_pagina": 101}, {"email": "a"}],
)
def test_parametros_invalidos_son_422(
    cliente: TestClient, cabeceras_admin: dict[str, str], params: dict[str, object]
) -> None:
    assert cliente.get(USUARIOS, params=params, headers=cabeceras_admin).status_code == 422


def test_suspender_y_reactivar(
    cliente: TestClient, cabeceras_admin: dict[str, str], repo_admin: RepoAdminFalso
) -> None:
    u = repo_admin.agregar()
    url = f"{USUARIOS}/{u['id']}"
    r = cliente.patch(
        url, json={"suspendido": True, "motivo": "Publica spam"}, headers=cabeceras_admin
    )
    assert r.status_code == 200
    assert r.json()["suspendido"] is True and r.json()["suspension_motivo"] == "Publica spam"
    r = cliente.patch(
        url, json={"suspendido": False, "motivo": "se ignora"}, headers=cabeceras_admin
    )
    assert r.json()["suspendido"] is False and r.json()["suspension_motivo"] is None


@pytest.mark.parametrize(
    "cuerpo",
    [
        {"suspendido": True},
        {"suspendido": True, "motivo": "no"},
        {"suspendido": True, "motivo": "x" * 201},
        {"suspendido": True, "motivo": "   "},
        {"suspendido": True, "motivo": "Spam", "rol": "admin"},
    ],
)
def test_suspension_invalida_es_422(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    repo_admin: RepoAdminFalso,
    cuerpo: dict[str, object],
) -> None:
    u = repo_admin.agregar()
    r = cliente.patch(f"{USUARIOS}/{u['id']}", json=cuerpo, headers=cabeceras_admin)
    assert r.status_code == 422
    assert u["suspendido"] is False


def test_no_se_suspende_a_si_mismo_ni_a_otro_admin(
    cliente: TestClient, emisor: EmisorTokens, repo_admin: RepoAdminFalso
) -> None:
    yo = repo_admin.agregar(rol="admin")
    otro = repo_admin.agregar(rol="admin")
    par = emisor.emitir_par(yo["id"], "MX-NORTE", "admin")
    cabeceras = {"Authorization": f"Bearer {par.acceso}"}
    cuerpo = {"suspendido": True, "motivo": "Prueba"}
    for objetivo in (yo, otro):
        r = cliente.patch(f"{USUARIOS}/{objetivo['id']}", json=cuerpo, headers=cabeceras)
        assert r.status_code == 403 and r.json()["type"].endswith("/rol-insuficiente")
    r = cliente.patch(f"{USUARIOS}/{uuid.uuid4()}", json=cuerpo, headers=cabeceras)
    assert r.status_code == 404


def test_metricas_con_y_sin_analitica(
    cliente: TestClient,
    cabeceras_admin: dict[str, str],
    repo_admin: RepoAdminFalso,
    fuente_analitica: FuenteAnaliticaFalsa,
) -> None:
    repo_admin.metricas = [
        {
            "region": "MX-NORTE",
            "categoria": "Ejercicio",
            "usuarios": 12,
            "habitos": 30,
            "racha_promedio": 6.25,
        }
    ]
    fuente_analitica.panel_admin = {
        "resumen": {"usuarios_activos": 542, "variacion": -35.3, "cumplimiento_global": 47.0}
    }
    r = cliente.get("/api/v1/admin/metricas", headers=cabeceras_admin)
    assert r.status_code == 200
    assert r.json() == {
        "resumen": {
            "usuarios_activos": 542,
            "variacion": -35.3,
            "cumplimiento_global": 47.0,
            "categorias_activas": 5,
        },
        "por_region": repo_admin.metricas,
    }


def test_metricas_sin_mongodb_no_fallan(
    cliente: TestClient, cabeceras_admin: dict[str, str], fuente_analitica: FuenteAnaliticaFalsa
) -> None:
    fuente_analitica.apagada = True
    r = cliente.get("/api/v1/admin/metricas", headers=cabeceras_admin)
    assert r.status_code == 200
    assert r.json()["resumen"] == {
        "usuarios_activos": None,
        "variacion": None,
        "cumplimiento_global": None,
        "categorias_activas": 5,
    }


@pytest.mark.parametrize(
    ("metodo", "ruta"),
    [
        ("GET", "/api/v1/admin/usuarios"),
        ("PATCH", f"/api/v1/admin/usuarios/{uuid.uuid4()}"),
        ("GET", "/api/v1/admin/metricas"),
        ("GET", "/api/v1/admin/cluster"),
    ],
)
def test_un_usuario_normal_recibe_403(
    cliente: TestClient, cabeceras: dict[str, str], metodo: str, ruta: str
) -> None:
    cuerpo = {"suspendido": False} if metodo == "PATCH" else None
    r = cliente.request(metodo, ruta, json=cuerpo, headers=cabeceras)
    assert r.status_code == 403


def test_salud_listo(servicios: Servicios, emisor: EmisorTokens) -> None:
    def app(primario: bool) -> TestClient:
        return TestClient(
            construir_app(servicios, emisor, lambda: True, revisar_primario=lambda: primario)
        )

    r = app(True).get("/api/v1/salud/listo")
    assert r.status_code == 200 and r.json() == {"estado": "listo"}
    r = app(False).get("/api/v1/salud/listo")
    assert r.status_code == 503 and r.json() == {"estado": "no-listo"}


def test_nosniff_en_todas_las_respuestas(cliente: TestClient) -> None:
    """Hallazgo de OWASP ZAP (1-dic): faltaba X-Content-Type-Options sin Nginx delante."""
    for r in (
        cliente.get("/api/v1/salud"),
        cliente.get(USUARIOS),
        cliente.get("/api/v1/no-existe"),
    ):
        assert r.headers["X-Content-Type-Options"] == "nosniff"
