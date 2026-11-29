"""Envío por SMTP sin servidor: se reemplaza smtplib por uno falso que anota lo que pasa.

Usa los fixtures `repo` y `emisor` de tests/conftest.py, pero no importa nada de ese archivo:
con el conftest del ETL (tests/unit/etl) el nombre "conftest" ya no es único.
"""

from email.message import EmailMessage
from typing import Any

import pytest

from kaizen.aplicacion.servicios import autenticacion
from kaizen.infraestructura.correo import smtp as modulo
from kaizen.infraestructura.correo.smtp import EnviadorSmtp
from kaizen.infraestructura.seguridad.contrasenas import HasherContrasenas
from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac
from kaizen.infraestructura.seguridad.tokens import EmisorTokens

HMAC_HEX = "11" * 32  # la misma llave de prueba que tests/conftest.py


class SmtpFalso:
    def __init__(self, host: str, puerto: int, timeout: float, context: Any = None) -> None:
        self.pasos: list[Any] = [("conectar", host, puerto, timeout, context is not None)]
        SmtpFalso.ultimo = self

    ultimo: "SmtpFalso"

    def __enter__(self) -> "SmtpFalso":
        return self

    def __exit__(self, *_: object) -> None:
        self.pasos.append("cerrar")

    def starttls(self, context: Any) -> None:
        self.pasos.append("starttls")

    def login(self, usuario: str, contrasena: str) -> None:
        self.pasos.append(("login", usuario))

    def send_message(self, mensaje: EmailMessage) -> None:
        self.pasos.append(mensaje)


@pytest.fixture(autouse=True)
def smtp_falso(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(modulo.smtplib, "SMTP", SmtpFalso)
    monkeypatch.setattr(modulo.smtplib, "SMTP_SSL", SmtpFalso)


def test_mailpit_sin_tls_ni_usuario() -> None:
    EnviadorSmtp("localhost", 1025, "Kaizen <no@kaizen.test>", "ninguno").enviar(
        "dani@correo.com", "Asunto", "Hola"
    )
    conectar, mensaje, cerrar = SmtpFalso.ultimo.pasos
    assert conectar == ("conectar", "localhost", 1025, 10, False)
    assert mensaje["To"] == "dani@correo.com" and mensaje["From"] == "Kaizen <no@kaizen.test>"
    assert mensaje["Subject"] == "Asunto" and mensaje.get_content().strip() == "Hola"
    assert cerrar == "cerrar"


def test_starttls_y_login() -> None:
    EnviadorSmtp("smtp.gmail.com", 587, "k@gmail.com", "starttls", "k@gmail.com", "x").enviar(
        "a@b.co", "A", "B"
    )
    pasos = SmtpFalso.ultimo.pasos
    assert pasos[1:3] == ["starttls", ("login", "k@gmail.com")]


def test_ssl_usa_certificado_verificado() -> None:
    EnviadorSmtp("smtp.x.com", 465, "k@x.com", "ssl").enviar("a@b.co", "A", "B")
    assert SmtpFalso.ultimo.pasos[0] == ("conectar", "smtp.x.com", 465, 10, True)


def test_sin_enviador_configurado_no_falla(
    caplog: pytest.LogCaptureFixture, repo: Any, emisor: EmisorTokens
) -> None:
    servicio = autenticacion.ServicioAutenticacion(
        repo, HasherContrasenas(), GeneradorHmac(HMAC_HEX), emisor
    )
    correo = autenticacion.CorreoRecuperacion("a@b.co", "Ana", "https://x/restablecer?token=t")
    servicio.enviar_recuperacion(correo)  # no truena: solo deja el aviso en la bitácora
    assert "No hay servidor de correo" in caplog.text


def test_enlace_con_parametros_previos(repo: Any, emisor: EmisorTokens) -> None:
    repo.agregar("demo@kaizen.test")
    servicio = autenticacion.ServicioAutenticacion(
        repo,
        HasherContrasenas(),
        GeneradorHmac(HMAC_HEX),
        emisor,
        url_restablecer="https://kaizen.test/app?ruta=restablecer",
    )
    correo = servicio.solicitar_recuperacion("demo@kaizen.test", None)
    assert correo is not None
    assert correo.enlace.startswith("https://kaizen.test/app?ruta=restablecer&token=")
