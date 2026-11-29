"""Casos de uso de la cuenta y la sesión (contrato v1.9, §2.1, §2.2 y §6.1).

Login, renovar y salir; registro; y recuperar y restablecer la contraseña (B4b).
"""

import hashlib
import logging
import secrets
import uuid
from collections.abc import Callable
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from uuid import UUID

from kaizen.aplicacion.puertos import CuentaLogin, EnviadorCorreo, NuevaCuenta, RepositorioAuth
from kaizen.dominio.excepciones import (
    CredencialesInvalidas,
    CuentaBloqueada,
    CuentaSuspendida,
    TokenInvalido,
    TokenReutilizado,
)
from kaizen.dominio.reglas.contrasena import PoliticaContrasena
from kaizen.infraestructura.seguridad.contrasenas import HasherContrasenas
from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac
from kaizen.infraestructura.seguridad.tokens import EmisorTokens, ParTokens

MAX_FALLOS = 10
TIEMPO_BLOQUEO = timedelta(minutes=15)
URL_RESTABLECER = "http://localhost:8080/restablecer"
ASUNTO_RECUPERACION = "Restablece tu contraseña de Kaizen"
TEXTO_RECUPERACION = """Hola, {nombre}:

Pediste restablecer tu contraseña de Kaizen. Abre este enlace para elegir una nueva:

{enlace}

El enlace vale 15 minutos y solo funciona una vez.
Si no fuiste tú, ignora este correo: tu contraseña no cambia.

Equipo Kaizen
"""

log = logging.getLogger("kaizen.auth")


def sha256_hex(texto: str) -> str:
    """En la base solo se guarda el hash del token del enlace, nunca el token."""
    return hashlib.sha256(texto.encode("utf-8")).hexdigest()


@dataclass(frozen=True, slots=True)
class DatosRegistro:
    nombre: str
    email: str
    contrasena: str
    pais: str
    estado: str | None
    consiente_senales: bool


@dataclass(frozen=True, slots=True)
class CorreoRecuperacion:
    """El correo que falta mandar (se manda en segundo plano, después de responder 202)."""

    para: str
    nombre: str
    enlace: str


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
        enviador: EnviadorCorreo | None = None,
        url_restablecer: str = URL_RESTABLECER,
    ) -> None:
        self._repo = repo
        self._enviador = enviador
        self._url_restablecer = url_restablecer
        self._politica = PoliticaContrasena()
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

    # ------------------------------------------------------------- registro (§6.1)

    def registrar(self, datos: DatosRegistro, ip: str | None) -> SesionIniciada:
        """Crea la cuenta y deja la sesión iniciada (201 con tokens, como el login)."""
        email = datos.email.strip().lower()
        self._politica.validar(datos.contrasena, email)
        password_hash = self._hasher.hashear(datos.contrasena)
        nueva = NuevaCuenta(
            id=uuid.uuid4(),
            email_hmac=self._hmac.correo(email),
            nombre=datos.nombre.strip(),
            email=email,
            password_hash=password_hash,
            pais=datos.pais,
            estado=datos.estado,
            consiente_senales=datos.consiente_senales,
        )
        ahora = self._reloj()

        def emitir(region: str) -> ParTokens:  # la región la calcula la base con país y estado
            return self._emisor.emitir_par(nueva.id, region, "usuario", ahora=ahora)

        region, par = self._repo.registrar_cuenta(nueva, emitir, ip)
        cuenta = CuentaLogin(
            nueva.id, region, nueva.nombre, "usuario", password_hash, 0, None, False
        )
        return SesionIniciada(par=par, cuenta=cuenta)

    # ------------------------------------------------------------- recuperar (B4b)

    def solicitar_recuperacion(self, email: str, ip: str | None) -> CorreoRecuperacion | None:
        """Guarda un enlace nuevo. Regresa el correo por mandar, o None si no hay que mandarlo.

        La ruta responde 202 igual en los dos casos, para no delatar qué correos existen.
        """
        email = email.strip().lower()
        token = secrets.token_urlsafe(32)  # 32 bytes al azar: el enlace no se puede adivinar
        nombre = self._repo.solicitar_recuperacion(self._hmac.correo(email), sha256_hex(token), ip)
        if nombre is None:  # no existe, está suspendida o pidió más de 3 en una hora
            return None
        separador = "&" if "?" in self._url_restablecer else "?"
        return CorreoRecuperacion(email, nombre, f"{self._url_restablecer}{separador}token={token}")

    def enviar_recuperacion(self, correo: CorreoRecuperacion) -> None:
        """Manda el correo. Corre en segundo plano: si falla, solo queda en la bitácora."""
        if self._enviador is None:
            log.warning("No hay servidor de correo configurado: no se mandó la recuperación")
            return
        texto = TEXTO_RECUPERACION.format(nombre=correo.nombre, enlace=correo.enlace)
        try:
            self._enviador.enviar(correo.para, ASUNTO_RECUPERACION, texto)
        except Exception as error:  # noqa: BLE001 - nunca debe tirar la tarea en segundo plano
            log.error("No se pudo mandar el correo de recuperación: %s", type(error).__name__)

    def restablecer(self, token: str, nueva: str, ip: str | None) -> None:
        """Cambia la contraseña con el enlace. La base desbloquea y cierra todas las sesiones."""
        self._politica.validar(nueva, "", campo="nueva")
        self._repo.restablecer(sha256_hex(token), self._hasher.hashear(nueva), ip)
