"""Casos de uso de la sesión: login, renovar y salir (contrato v1.9, §2.1, §2.2 y §6.1)."""

from collections.abc import Callable
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from uuid import UUID

from kaizen.aplicacion.puertos import CuentaLogin, RepositorioAuth
from kaizen.dominio.excepciones import (
    CredencialesInvalidas,
    CuentaBloqueada,
    CuentaSuspendida,
    TokenInvalido,
    TokenReutilizado,
)
from kaizen.infraestructura.seguridad.contrasenas import HasherContrasenas
from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac
from kaizen.infraestructura.seguridad.tokens import EmisorTokens, ParTokens

MAX_FALLOS = 10
TIEMPO_BLOQUEO = timedelta(minutes=15)


@dataclass(frozen=True, slots=True)
class SesionIniciada:
    par: ParTokens
    cuenta: CuentaLogin


@dataclass(frozen=True, slots=True)
class SesionRenovada:
    par: ParTokens
    usuario_id: UUID
    region: str
    nombre: str
    rol: str


class ServicioAutenticacion:
    def __init__(
        self,
        repo: RepositorioAuth,
        hasher: HasherContrasenas,
        hmac: GeneradorHmac,
        emisor: EmisorTokens,
        reloj: Callable[[], datetime] = lambda: datetime.now(UTC),
    ) -> None:
        self._repo = repo
        self._hasher = hasher
        self._hmac = hmac
        self._emisor = emisor
        self._reloj = reloj
        # Hash de relleno: si el correo no existe se verifica contra él, para que la respuesta
        # tarde lo mismo y no delate qué correos están registrados.
        self._hash_relleno = hasher.hashear("relleno-para-tiempo-constante")

    def iniciar_sesion(self, email: str, contrasena: str, ip: str | None) -> SesionIniciada:
        ahora = self._reloj()
        cuenta = self._repo.buscar_cuenta(self._hmac.correo(email))

        if cuenta is None:
            self._hasher.verificar(self._hash_relleno, contrasena)
            self._repo.auditar(None, None, "auth.login", "fallo", ip)
            raise CredencialesInvalidas("Correo o contraseña incorrectos")

        if cuenta.bloqueado_hasta is not None and cuenta.bloqueado_hasta > ahora:
            self._repo.auditar(cuenta.id, cuenta.region, "auth.login", "denegado", ip)
            raise CuentaBloqueada(int((cuenta.bloqueado_hasta - ahora).total_seconds()) + 1)

        if not self._hasher.verificar(cuenta.password_hash, contrasena):
            intentos = cuenta.intentos_fallidos + 1
            bloqueo = ahora + TIEMPO_BLOQUEO if intentos >= MAX_FALLOS else None
            self._repo.registrar_fallo(cuenta, 0 if bloqueo else intentos, bloqueo, ip)
            raise CredencialesInvalidas("Correo o contraseña incorrectos")

        # La suspensión solo se revela si la contraseña fue correcta (contrato §6.1)
        if cuenta.suspendida:
            self._repo.auditar(cuenta.id, cuenta.region, "auth.login", "denegado", ip)
            raise CuentaSuspendida("La cuenta está suspendida")

        par = self._emisor.emitir_par(cuenta.id, cuenta.region, cuenta.rol, ahora=ahora)
        nuevo_hash = (
            self._hasher.hashear(contrasena)
            if self._hasher.necesita_rehash(cuenta.password_hash)
            else None
        )
        self._repo.registrar_exito(cuenta, par, nuevo_hash, ip)
        return SesionIniciada(par=par, cuenta=cuenta)

    # ------------------------------------------------------------- renovar y salir (§2.1)

    def _claims_renovacion(self, token: str) -> tuple[UUID, str, UUID, UUID]:
        """Verifica el token de renovación y regresa (usuario, región, jti, familia)."""
        claims = self._emisor.verificar(token, "renovacion")
        try:
            return (
                UUID(claims["sub"]),
                claims["region"],
                UUID(claims["jti"]),
                UUID(claims["fam"]),
            )
        except (KeyError, ValueError) as error:
            raise TokenInvalido("Token sin los datos de la sesión") from error

    def renovar(self, token_renovacion: str, ip: str | None) -> SesionRenovada:
        """Rota el token: revoca el usado y entrega un par nuevo de la misma familia.

        Si el token ya se había rotado, alguien lo copió: se cierra toda la familia (§2.1).
        """
        usuario_id, region, jti, familia = self._claims_renovacion(token_renovacion)
        sesion = self._repo.buscar_sesion(region, usuario_id, jti)
        if sesion is None:
            raise TokenInvalido("La sesión no existe")
        if sesion.reemplazada:
            self._repo.revocar_familia(region, usuario_id, familia, "auth.reutilizado", ip)
            raise TokenReutilizado("El token de renovación ya se había usado")
        if sesion.revocada:  # se cerró con /auth/salir o al cambiar la contraseña
            raise TokenInvalido("La sesión ya se cerró")
        if sesion.suspendida:
            self._repo.auditar(usuario_id, region, "auth.renovar", "denegado", ip)
            raise CuentaSuspendida("La cuenta está suspendida")
        par = self._emisor.emitir_par(
            usuario_id, region, sesion.rol, familia=familia, ahora=self._reloj()
        )
        if not self._repo.rotar_sesion(region, usuario_id, jti, par, ip):
            # otra petición la rotó al mismo tiempo: se trata como reutilización
            self._repo.revocar_familia(region, usuario_id, familia, "auth.reutilizado", ip)
            raise TokenReutilizado("El token de renovación ya se había usado")
        return SesionRenovada(par, usuario_id, region, sesion.nombre, sesion.rol)

    def cerrar_sesion(self, usuario_id: UUID, token_renovacion: str, ip: str | None) -> None:
        """Revoca la sesión (toda su familia). Repetirlo no falla."""
        dueno, region, _jti, familia = self._claims_renovacion(token_renovacion)
        if dueno != usuario_id:  # el token de renovación es de otra persona
            raise TokenInvalido("El token no es de este usuario")
        self._repo.revocar_familia(region, usuario_id, familia, "auth.salir", ip)
