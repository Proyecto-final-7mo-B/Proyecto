"""POST /auth/registro, /auth/recuperar y /auth/restablecer con repositorio y correo falsos."""

import re
from typing import Any

import pytest
from fastapi.testclient import TestClient

from conftest import CLAVE, EnviadorFalso, RepoFalso

REGISTRO = "/api/v1/auth/registro"
LOGIN = "/api/v1/auth/login"
RECUPERAR = "/api/v1/auth/recuperar"
RESTABLECER = "/api/v1/auth/restablecer"
NUEVA = "Otra-Contrasena-Larga-2026"
AVISO = {"detalle": "Si el correo está registrado, te enviamos un enlace."}


def cuerpo(**cambios: Any) -> dict[str, Any]:
    datos = {
        "nombre": "Daniela",
        "email": "dani@correo.com",
        "contrasena": CLAVE + "-extra",
        "pais": "MX",
        "estado": "JAL",
        "acepta_aviso": True,
        "consiente_senales": False,
    }
    return datos | cambios


def token_del_correo(correos: EnviadorFalso) -> str:
    _para, _asunto, texto = correos.enviados[-1]
    encontrado = re.search(r"\?token=([A-Za-z0-9_-]+)", texto)
    assert encontrado, texto
    return encontrado.group(1)


# ---------------------------------------------------------------- registro


def test_registro_201_con_tokens_y_la_region_de_la_base(cliente: TestClient) -> None:
    r = cliente.post(REGISTRO, json=cuerpo(nombre="  Daniela  ", email=" Dani@Correo.com "))
    assert r.status_code == 201, r.text
    assert r.headers["cache-control"] == "no-store"
    p = r.json()
    assert set(p) == {"token_acceso", "token_renovacion", "tipo", "expira_en", "usuario"}
    assert p["usuario"]["nombre"] == "Daniela"
    assert p["usuario"]["rol"] == "usuario" and p["usuario"]["region"] == "MX-NORTE"
    # ya puede entrar con su correo normalizado y renovar la sesión del registro
    r = cliente.post(LOGIN, json={"email": "dani@correo.com", "contrasena": CLAVE + "-extra"})
    assert r.status_code == 200
    r = cliente.post("/api/v1/auth/renovar", json={"token_renovacion": p["token_renovacion"]})
    assert r.status_code == 200


def test_registro_latam_sin_estado(cliente: TestClient) -> None:
    r = cliente.post(REGISTRO, json=cuerpo(pais="CO", estado=None))
    assert r.status_code == 201
    assert r.json()["usuario"]["region"] == "LATAM"


def test_registro_correo_repetido_409_generico(cliente: TestClient) -> None:
    assert cliente.post(REGISTRO, json=cuerpo()).status_code == 201
    r = cliente.post(REGISTRO, json=cuerpo(email="DANI@correo.com", nombre="Otra"))
    assert r.status_code == 409
    assert r.json()["type"].endswith("/registro-rechazado")
    assert "correo" not in r.json()["title"].lower()  # no confirma que el correo existe


def test_registro_pais_fuera_del_servicio_422(cliente: TestClient) -> None:
    r = cliente.post(REGISTRO, json=cuerpo(pais="US", estado=None))
    assert r.status_code == 422
    assert r.json()["type"].endswith("/region-invalida")


@pytest.mark.parametrize(
    ("cambios", "campo"),
    [
        ({"acepta_aviso": False}, "acepta_aviso"),
        ({"estado": None}, None),  # México sin estado
        ({"pais": "CO", "estado": "JAL"}, None),  # solo México lleva estado
        ({"pais": "mx"}, "pais"),
        ({"nombre": "   "}, "nombre"),
        ({"nombre": "x" * 81}, "nombre"),
        ({"email": "no-es-correo"}, "email"),
        ({"region": "LATAM"}, "region"),  # la región la calcula la base, no la app
    ],
)
def test_registro_validaciones_422(
    cliente: TestClient, cambios: dict[str, Any], campo: str | None
) -> None:
    r = cliente.post(REGISTRO, json=cuerpo(**cambios))
    assert r.status_code == 422, r.text
    assert r.json()["type"].endswith("/validacion")
    if campo:
        assert campo in [e["campo"] for e in r.json()["errores"]]


@pytest.mark.parametrize("contrasena", ["corta", "kaizenkaizenkaizen", "daniela.larga@correo.com"])
def test_registro_politica_de_contrasena(cliente: TestClient, contrasena: str) -> None:
    r = cliente.post(REGISTRO, json=cuerpo(email="daniela.larga@correo.com", contrasena=contrasena))
    assert r.status_code == 422
    assert r.json()["errores"][0]["campo"] == "contrasena"


# ---------------------------------------------------------------- recuperar y restablecer


def test_recuperar_manda_el_correo_con_el_enlace(
    cliente: TestClient, repo: RepoFalso, correos: EnviadorFalso
) -> None:
    repo.agregar("demo@kaizen.test", nombre="Daniela")
    r = cliente.post(RECUPERAR, json={"email": " Demo@Kaizen.test "})
    assert r.status_code == 202
    assert r.json() == AVISO
    para, asunto, texto = correos.enviados[0]
    assert para == "demo@kaizen.test"
    assert asunto == "Restablece tu contraseña de Kaizen"
    assert texto.startswith("Hola, Daniela:")
    assert "https://kaizen.test/restablecer?token=" in texto and "15 minutos" in texto
    # en la base solo queda el hash del token, nunca el token
    assert token_del_correo(correos) not in repo.enlaces


@pytest.mark.parametrize("caso", ["no_existe", "suspendida"])
def test_recuperar_responde_igual_y_no_manda_nada(
    cliente: TestClient, repo: RepoFalso, correos: EnviadorFalso, caso: str
) -> None:
    if caso == "suspendida":
        repo.agregar("demo@kaizen.test", suspendida=True)
    r = cliente.post(RECUPERAR, json={"email": "demo@kaizen.test"})
    assert r.status_code == 202 and r.json() == AVISO
    assert correos.enviados == []


def test_recuperar_maximo_3_por_hora(
    cliente: TestClient, repo: RepoFalso, correos: EnviadorFalso
) -> None:
    repo.agregar("demo@kaizen.test")
    for _ in range(4):
        assert cliente.post(RECUPERAR, json={"email": "demo@kaizen.test"}).status_code == 202
    assert len(correos.enviados) == 3


def test_si_el_smtp_falla_igual_responde_202(
    cliente: TestClient, repo: RepoFalso, correos: EnviadorFalso
) -> None:
    repo.agregar("demo@kaizen.test")
    correos.falla = True
    r = cliente.post(RECUPERAR, json={"email": "demo@kaizen.test"})
    assert r.status_code == 202 and r.json() == AVISO


def test_restablecer_cambia_la_contrasena_y_cierra_las_sesiones(
    cliente: TestClient, repo: RepoFalso, correos: EnviadorFalso
) -> None:
    repo.agregar("demo@kaizen.test", intentos_fallidos=9)
    sesion = cliente.post(LOGIN, json={"email": "demo@kaizen.test", "contrasena": CLAVE}).json()
    cliente.post(RECUPERAR, json={"email": "demo@kaizen.test"})
    token = token_del_correo(correos)

    r = cliente.post(RESTABLECER, json={"token": token, "nueva": NUEVA})
    assert r.status_code == 204

    viejo = cliente.post(LOGIN, json={"email": "demo@kaizen.test", "contrasena": CLAVE})
    assert viejo.status_code == 401
    nuevo = cliente.post(LOGIN, json={"email": "demo@kaizen.test", "contrasena": NUEVA})
    assert nuevo.status_code == 200
    r = cliente.post("/api/v1/auth/renovar", json={"token_renovacion": sesion["token_renovacion"]})
    assert r.status_code == 401  # la sesión de antes ya se cerró

    r = cliente.post(RESTABLECER, json={"token": token, "nueva": NUEVA + "x"})
    assert r.status_code == 400  # un solo uso
    assert r.json()["type"].endswith("/enlace-invalido")


def test_solo_vale_el_enlace_mas_reciente(
    cliente: TestClient, repo: RepoFalso, correos: EnviadorFalso
) -> None:
    repo.agregar("demo@kaizen.test")
    cliente.post(RECUPERAR, json={"email": "demo@kaizen.test"})
    primero = token_del_correo(correos)
    cliente.post(RECUPERAR, json={"email": "demo@kaizen.test"})
    r = cliente.post(RESTABLECER, json={"token": primero, "nueva": NUEVA})
    assert r.status_code == 400
    r = cliente.post(RESTABLECER, json={"token": token_del_correo(correos), "nueva": NUEVA})
    assert r.status_code == 204


def test_restablecer_token_inventado_400(cliente: TestClient) -> None:
    r = cliente.post(RESTABLECER, json={"token": "x" * 43, "nueva": NUEVA})
    assert r.status_code == 400
    assert r.json()["type"].endswith("/enlace-invalido")


def test_restablecer_contrasena_debil_422_en_el_campo_nueva(
    cliente: TestClient, repo: RepoFalso, correos: EnviadorFalso
) -> None:
    repo.agregar("demo@kaizen.test")
    cliente.post(RECUPERAR, json={"email": "demo@kaizen.test"})
    r = cliente.post(RESTABLECER, json={"token": token_del_correo(correos), "nueva": "corta"})
    assert r.status_code == 422
    assert r.json()["errores"][0]["campo"] == "nueva"
