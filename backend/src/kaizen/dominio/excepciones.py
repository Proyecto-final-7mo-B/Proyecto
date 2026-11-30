"""Errores propios del sistema.

Todas heredan de KaizenError. La API las traduce a respuestas HTTP (application/problem+json);
su texto nunca se muestra tal cual al usuario.
"""


class KaizenError(Exception):
    """Base de todos los errores de Kaizen."""


class ErrorDominio(KaizenError):
    """Una regla del negocio no se cumple."""


class ValidacionError(ErrorDominio):
    """El dato tiene la forma correcta pero un valor inválido (HTTP 422)."""

    def __init__(self, mensaje: str, campo: str | None = None) -> None:
        super().__init__(mensaje)
        self.campo = campo


class ErrorSeguridad(KaizenError):
    """Base de los errores de criptografía y autenticación."""


class DatoAlterado(ErrorSeguridad):
    """Un dato cifrado no pasó la verificación de integridad (tag de AES-GCM)."""


class TokenInvalido(ErrorSeguridad):
    """El JWT no es válido: firma, tipo, emisor o vencimiento (HTTP 401)."""


class TokenReutilizado(ErrorSeguridad):
    """Alguien presentó un token de renovación ya rotado: se cierra toda la familia (HTTP 401)."""


class CredencialesInvalidas(ErrorSeguridad):
    """Correo o contraseña incorrectos; el mismo error exista o no la cuenta (HTTP 401)."""


class CuentaSuspendida(ErrorSeguridad):
    """El administrador suspendió la cuenta (HTTP 403, KZ012)."""


class EnlaceInvalido(ErrorSeguridad):
    """El enlace de recuperación no existe, ya se usó o venció (HTTP 400, KZ015)."""


class CuentaBloqueada(ErrorSeguridad):
    """Demasiados intentos fallidos: bloqueada por un tiempo (HTTP 429)."""

    def __init__(self, segundos: int) -> None:
        super().__init__(f"Cuenta bloqueada por {segundos} s")
        self.segundos = segundos


# ---- Errores de reglas que también hace cumplir la base (contrato §3) ----


class NoEncontrado(ErrorDominio):
    """No existe o es de otro usuario: la misma respuesta en los dos casos (anti-IDOR, KZ004)."""


class RegistroRechazado(ErrorDominio):
    """No se pudo registrar (el correo ya existe); el mensaje es genérico (HTTP 409, KZ001)."""


class FechaFueraDeRango(ErrorDominio):
    """Fecha no válida para la operación (KZ003)."""


class RegionInvalida(ErrorDominio):
    """País o estado fuera del servicio (KZ002)."""


class OperacionNoPermitida(ErrorDominio):
    """La regla del negocio no deja hacer el cambio (KZ006)."""


class SugerenciaResuelta(ErrorDominio):
    """La sugerencia de la Escalera ya se aceptó, rechazó o expiró (HTTP 409, KZ005)."""


class CapsulaSellada(ErrorDominio):
    """La racha todavía no llega al objetivo de la cápsula (HTTP 409, KZ005 al abrir)."""

    def __init__(self, racha: int, objetivo: int) -> None:
        super().__init__(f"Racha {racha} de {objetivo}")
        self.racha = racha
        self.objetivo = objetivo


class HabitoArchivado(ErrorDominio):
    """El hábito está archivado (KZ007)."""


class ConsentimientoRequerido(ErrorDominio):
    """Falta el consentimiento de señales (KZ008)."""


class RolInsuficiente(ErrorDominio):
    """Se necesita el rol de administrador (KZ010)."""


class NombreDuplicado(ErrorDominio):
    """Ya existe una categoría con ese nombre (KZ013)."""


class CategoriaInactiva(ErrorDominio):
    """La categoría está desactivada (KZ014)."""


class UnidadNoPermitida(ErrorDominio):
    """La unidad no es una de las permitidas para la subcategoría (KZ016)."""


class SubcategoriaInactiva(ErrorDominio):
    """La subcategoría está desactivada (KZ017)."""


class HabitoRecomendado(ErrorDominio):
    """Un hábito recomendado conserva su categoría, subcategoría y unidad (KZ019)."""


class RecomendacionNoDisponible(ErrorDominio):
    """La recomendación no existe, está inactiva o su subcategoría se desactivó (KZ018)."""


# ---- Servicios externos ----


class ServicioNoDisponible(KaizenError):
    """Algo que la API todavía no puede consultar, como el estado del clúster (HTTP 503)."""


class AnaliticaNoDisponible(KaizenError):
    """MongoDB del HomeLab no responde en 2 s o el ETL todavía no ha corrido (HTTP 503)."""
