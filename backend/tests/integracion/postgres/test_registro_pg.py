"""Registro, recuperar y restablecer contra el PostgreSQL local (procedimientos reales).

Se salta sin base: corre con KAIZEN_PRUEBAS_INTEGRACION=1 y el .env de desarrollo.
Cada corrida crea una cuenta nueva con un correo al azar (@kaizen.test).
"""

import os
import re
import uuid
from collections.abc import Iterator
from typing import Any

import pytest
from fastapi.testclient import TestClient

pytestmark = pytest.mark.skipif(
    os.environ.get("KAIZEN_PRUEBAS_INTEGRACION") != "1",
    reason="sin base de datos local (KAIZEN_PRUEBAS_INTEGRACION=1 para correrla)",
)

CLAVE = "Registro-de-prueba-2026"
NUEVA = "Restablecida-de-prueba-2026"


class Buzon:
    def __init__(self) -> None:
        self.textos: list[str] = []

    def enviar(self, para: str, asunto: str, texto: str) -> None:
        self.textos.append(texto)


@pytest.fixture(scope="module")
def piezas() -> Iterator[tuple[Any, Buzon, TestClient]]:
    from kaizen.api.main import crear_app
    from kaizen.aplicacion.servicios.autenticacion import ServicioAutenticacion
    from kaizen.config import Configuracion
    from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo, crear_pool
    from kaizen.infraestructura.postgres.repositorio_auth import RepositorioAuthPg
    from kaizen.infraestructura.seguridad.contrasenas import HasherContrasenas
    from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac
    from kaizen.infraestructura.seguridad.tokens import EmisorTokens

    cfg = Configuracion()  # type: ignore[call-arg]
    pool = crear_pool(cfg)
    buzon = Buzon()
    servicio = ServicioAutenticacion(
        RepositorioAuthPg(UnidadDeTrabajo(pool)),
        HasherContrasenas(),
        GeneradorHmac(cfg.email_hmac_key.get_secret_value()),
        EmisorTokens(cfg.jwt_llave_privada.get_secret_value(), cfg.jwt_kid),
        enviador=buzon,
        url_restablecer="http://localhost:8080/restablecer",
    )
    with TestClient(crear_app()) as cliente:
        yield servicio, buzon, cliente
    pool.close()


def test_registro_recuperar_y_restablecer(piezas: tuple[Any, Buzon, TestClient]) -> None:
    from kaizen.dominio.excepciones import CredencialesInvalidas, EnlaceInvalido

    servicio, buzon, cliente = piezas
    correo = f"prueba-{uuid.uuid4().hex[:10]}@kaizen.test"
    datos = {
        "nombre": "Prueba registro",
        "email": correo,
        "contrasena": CLAVE,
        "pais": "MX",
        "estado": "CMX",
        "acepta_aviso": True,
        "consiente_senales": True,
    }

    r = cliente.post("/api/v1/auth/registro", json=datos)
    assert r.status_code == 201, r.text
    registro = r.json()
    assert registro["usuario"]["region"] == "MX-CENTRO-SUR"  # la calculó fn_region
    token = {"Authorization": f"Bearer {registro['token_acceso']}"}
    assert cliente.get("/api/v1/habitos", headers=token).status_code == 200

    r = cliente.post("/api/v1/auth/registro", json=datos | {"nombre": "Otra"})
    assert r.status_code == 409 and r.json()["type"].endswith("/registro-rechazado")
    r = cliente.post("/api/v1/auth/registro", json=datos | {"estado": "XXX"})
    assert r.status_code == 422 and r.json()["type"].endswith("/region-invalida")

    assert servicio.solicitar_recuperacion("nadie@kaizen.test", None) is None
    pendiente = servicio.solicitar_recuperacion(correo.upper(), "127.0.0.1")
    assert pendiente is not None and pendiente.nombre == "Prueba registro"
    servicio.enviar_recuperacion(pendiente)
    encontrado = re.search(r"token=([A-Za-z0-9_-]+)", buzon.textos[-1])
    assert encontrado

    servicio.restablecer(encontrado.group(1), NUEVA, "127.0.0.1")
    with pytest.raises(EnlaceInvalido):  # un solo uso
        servicio.restablecer(encontrado.group(1), NUEVA, None)
    with pytest.raises(CredencialesInvalidas):
        servicio.iniciar_sesion(correo, CLAVE, None)
    assert servicio.iniciar_sesion(correo, NUEVA, None).cuenta.region == "MX-CENTRO-SUR"

    # restablecer cerró la sesión del registro
    r = cliente.post(
        "/api/v1/auth/renovar", json={"token_renovacion": registro["token_renovacion"]}
    )
    assert r.status_code == 401
