"""Casos de uso de la cuenta del usuario (contrato v1.9, §6.2): derechos ARCO de la LFPDPPP.

- Acceso: ver la cuenta y descargar todos sus datos (`GET /cuenta/datos`).
- Rectificación: cambiar el nombre. El correo y el país no se cambian desde la app.
- Cancelación: borrar la cuenta con todo lo suyo (`DELETE /cuenta`, pide la contraseña).
- Oposición: retirar el consentimiento de señales, que además borra las ya guardadas.

Confirmar la contraseña cuenta para el bloqueo igual que el login: 10 fallos = 15 minutos.
"""

from collections.abc import Callable
from datetime import UTC, datetime
from typing import Any

from kaizen.aplicacion.puertos import Cifrador, Objeto, RepositorioCuenta, UsuarioActual
from kaizen.aplicacion.servicios.autenticacion import MAX_FALLOS, TIEMPO_BLOQUEO
from kaizen.dominio.excepciones import (
    CredencialesInvalidas,
    CuentaBloqueada,
    NoEncontrado,
    ValidacionError,
)
from kaizen.dominio.reglas.contrasena import PoliticaContrasena
from kaizen.infraestructura.seguridad.contrasenas import HasherContrasenas


class ServicioCuenta:
    def __init__(
        self,
        repo: RepositorioCuenta,
        hasher: HasherContrasenas,
        cifrador: Cifrador,
        reloj: Callable[[], datetime] = lambda: datetime.now(UTC),
    ) -> None:
        self._repo = repo
        self._hasher = hasher
        self._cifrador = cifrador
        self._reloj = reloj
        self._politica = PoliticaContrasena()

    def ver(self, usuario: UsuarioActual, zona: str) -> Objeto:
        datos = self._repo.cuenta(usuario, zona)
        if datos is None:  # la cuenta se borró y el token de acceso aún no vence
            raise NoEncontrado("Cuenta no encontrada")
        return datos

    def cambiar_nombre(self, usuario: UsuarioActual, zona: str, nombre: str) -> Objeto:
        self._repo.cambiar_nombre(usuario, zona, nombre)
        return self.ver(usuario, zona)

    def _confirmar(
        self, usuario: UsuarioActual, contrasena: str, accion: str, ip: str | None
    ) -> str:
        """Revisa la contraseña actual; un error cuenta para el bloqueo. Regresa el correo."""
        cred = self._repo.credenciales(usuario)
        if cred is None:
            raise NoEncontrado("Cuenta no encontrada")
        ahora = self._reloj()
        if cred.bloqueado_hasta is not None and cred.bloqueado_hasta > ahora:
            raise CuentaBloqueada(int((cred.bloqueado_hasta - ahora).total_seconds()) + 1)
        if not self._hasher.verificar(cred.password_hash, contrasena):
            intentos = cred.intentos_fallidos + 1
            bloqueo = ahora + TIEMPO_BLOQUEO if intentos >= MAX_FALLOS else None
            self._repo.registrar_fallo(usuario, 0 if bloqueo else intentos, bloqueo, accion, ip)
            raise CredencialesInvalidas("La contraseña no es correcta")
        return cred.email

    def cambiar_contrasena(
        self, usuario: UsuarioActual, actual: str, nueva: str, ip: str | None
    ) -> None:
        """Cambia la contraseña y cierra las demás sesiones; la de este dispositivo sigue."""
        correo = self._confirmar(usuario, actual, "usuario.cambio_contrasena", ip)
        self._politica.validar(nueva, correo, campo="nueva")
        if nueva == actual:
            raise ValidacionError("La nueva contraseña debe ser distinta de la actual", "nueva")
        self._repo.cambiar_contrasena(usuario, self._hasher.hashear(nueva), ip)

    def consentimientos(self, usuario: UsuarioActual, zona: str, senales: bool) -> Objeto:
        """Dar el consentimiento de señales, o retirarlo (oposición) y borrar las guardadas."""
        if senales:
            self._repo.consentir_senales(usuario, zona)
            return {"senales": True, "senales_borradas": 0}
        return {"senales": False, "senales_borradas": self._repo.retirar_senales(usuario, zona)}

    def exportar(self, usuario: UsuarioActual, zona: str) -> Objeto:
        """Todos los datos del usuario (acceso y portabilidad), con el mensaje de las abiertas."""
        datos = self._repo.exportar(usuario, zona)
        capsulas: list[dict[str, Any]] = []
        for c in datos.get("capsulas", []):
            c = dict(c)
            cifrado = c.pop("mensaje_cifrado", None)
            c["mensaje"] = None if cifrado is None else self._cifrador.descifrar(cifrado, c["id"])
            capsulas.append(c)
        return {"exportado_en": self._reloj()} | datos | {"capsulas": capsulas}

    def eliminar(self, usuario: UsuarioActual, contrasena: str, ip: str | None) -> None:
        """Cancelación: borra la cuenta y todo lo suyo. La bitácora conserva el evento."""
        self._confirmar(usuario, contrasena, "usuario.cancelacion", ip)
        self._repo.eliminar(usuario, ip)
