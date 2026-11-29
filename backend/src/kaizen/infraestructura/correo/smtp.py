"""Manda correos por SMTP (implementa aplicacion.puertos.EnviadorCorreo).

En local va a Mailpit (localhost:1025, sin TLS ni usuario) y se ve en http://localhost:8025.
En producción, una cuenta SMTP con STARTTLS en el 587 (o SSL en el 465).
"""

import smtplib
import ssl
from email.message import EmailMessage
from typing import Literal

ModoTls = Literal["starttls", "ssl", "ninguno"]


class EnviadorSmtp:
    def __init__(
        self,
        host: str,
        puerto: int,
        remitente: str,
        tls: ModoTls = "starttls",
        usuario: str = "",
        contrasena: str = "",
        espera_s: float = 10,
    ) -> None:
        self._host = host
        self._puerto = puerto
        self._remitente = remitente
        self._tls = tls
        self._usuario = usuario
        self._contrasena = contrasena
        self._espera = espera_s

    def _abrir(self) -> smtplib.SMTP:
        contexto = ssl.create_default_context()  # verifica el certificado del servidor
        if self._tls == "ssl":
            return smtplib.SMTP_SSL(
                self._host, self._puerto, timeout=self._espera, context=contexto
            )
        smtp = smtplib.SMTP(self._host, self._puerto, timeout=self._espera)
        if self._tls == "starttls":
            smtp.starttls(context=contexto)
        return smtp

    def enviar(self, para: str, asunto: str, texto: str) -> None:
        mensaje = EmailMessage()  # arma las cabeceras de forma segura (sin inyección de cabeceras)
        mensaje["From"] = self._remitente
        mensaje["To"] = para
        mensaje["Subject"] = asunto
        mensaje.set_content(texto)
        with self._abrir() as smtp:
            if self._usuario:
                smtp.login(self._usuario, self._contrasena)
            smtp.send_message(mensaje)
