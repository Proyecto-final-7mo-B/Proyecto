"""Puertos: interfaces (Protocol) que la infraestructura implementa.

El servicio de autenticación depende de estas interfaces, no de PostgreSQL. Así se prueba con
un repositorio falso en memoria y en producción se usa el de PostgreSQL (inversión de dependencias).
"""

from collections.abc import Callable
from dataclasses import dataclass
from datetime import date, datetime
from decimal import Decimal
from typing import Any, Protocol
from uuid import UUID

from kaizen.dominio.excepciones import KaizenError
from kaizen.dominio.reglas.laboratorio import HabitoLaboratorio
from kaizen.dominio.reglas.progreso import DatosProgreso
from kaizen.infraestructura.seguridad.tokens import ParTokens


@dataclass(frozen=True, slots=True)
class CuentaLogin:
    """Lo que el login necesita saber de un usuario."""

    id: UUID
    region: str
    nombre: str
    rol: str
    password_hash: str
    intentos_fallidos: int
    bloqueado_hasta: datetime | None
    suspendida: bool


@dataclass(frozen=True, slots=True)
class SesionGuardada:
    """Lo que renovar necesita saber de una fila de sesion y de su usuario."""

    revocada: bool
    reemplazada: bool  # revocada porque ya se rotó: presentarla otra vez es robo de token
    nombre: str
    rol: str
    suspendida: bool


@dataclass(frozen=True, slots=True)
class NuevaCuenta:
    """Lo que se guarda al registrarse. El correo va en claro y también como HMAC (directorio)."""

    id: UUID
    email_hmac: str
    nombre: str
    email: str
    password_hash: str
    pais: str
    estado: str | None
    consiente_senales: bool


class RepositorioAuth(Protocol):
    def buscar_cuenta(self, email_hmac: str) -> CuentaLogin | None: ...

    def registrar_fallo(
        self, cuenta: CuentaLogin, intentos: int, bloqueado_hasta: datetime | None, ip: str | None
    ) -> None: ...

    def registrar_exito(
        self, cuenta: CuentaLogin, par: ParTokens, nuevo_hash: str | None, ip: str | None
    ) -> None: ...

    def auditar(
        self,
        usuario_id: UUID | None,
        region: str | None,
        accion: str,
        resultado: str,
        ip: str | None,
    ) -> None: ...

    def buscar_sesion(self, region: str, usuario_id: UUID, jti: UUID) -> SesionGuardada | None: ...

    def rotar_sesion(
        self, region: str, usuario_id: UUID, jti_viejo: UUID, par: ParTokens, ip: str | None
    ) -> bool: ...

    def revocar_familia(
        self, region: str, usuario_id: UUID, familia: UUID, accion: str, ip: str | None
    ) -> None: ...

    def registrar_cuenta(
        self, cuenta: NuevaCuenta, emitir: Callable[[str], ParTokens], ip: str | None
    ) -> tuple[str, ParTokens]:
        """Crea la cuenta y su primera sesión en una transacción. `emitir(region)` da los tokens."""
        ...

    def solicitar_recuperacion(
        self, email_hmac: str, token_hash: str, ip: str | None
    ) -> str | None:
        """Guarda el enlace. Regresa el nombre si hay que mandar el correo, o None si no."""
        ...

    def restablecer(self, token_hash: str, password_hash: str, ip: str | None) -> None: ...


class EnviadorCorreo(Protocol):
    def enviar(self, para: str, asunto: str, texto: str) -> None: ...


# ---------------------------------------------------------------------------------------------
# Hábitos y catálogo (contrato v1.6, §6.3 y §6.4)
# ---------------------------------------------------------------------------------------------


@dataclass(frozen=True, slots=True)
class UsuarioActual:
    """Quién hace la petición: sale del token de acceso, nunca del cuerpo (anti-IDOR)."""

    id: UUID
    region: str
    rol: str
    sesion: UUID | None = None  # claim sid: la fila de `sesion` del par de tokens actual


@dataclass(frozen=True, slots=True)
class FrecuenciaDatos:
    tipo: str  # diaria | dias_semana | n_por_semana
    dias_semana: int | None = None
    veces_semana: int | None = None


@dataclass(frozen=True, slots=True)
class NuevoHabito:
    nombre: str
    subcategoria_id: UUID
    frecuencia: FrecuenciaDatos
    meta: Decimal
    unidad: str
    escalera_activa: bool = True
    prioridad: int = 2
    intencion: str | None = None


@dataclass(frozen=True, slots=True)
class HabitoDesdeRecomendacion:
    """Crear desde una recomendación: la base copia nombre, meta, unidad, frecuencia e intención."""

    recomendacion_id: UUID
    prioridad: int = 2
    escalera_activa: bool = True


@dataclass(frozen=True, slots=True)
class Recomendacion:
    """Alta o cambio de una recomendación (administración)."""

    clave: str
    subcategoria_id: UUID
    nombre: str
    unidad: str
    meta: Decimal
    frecuencia: FrecuenciaDatos
    momento: str
    porque: str
    fuentes: str
    activo: bool = True
    orden: int = 99


@dataclass(frozen=True, slots=True)
class ConsultaEvaluacion:
    subcategoria_id: UUID
    unidad: str
    meta: Decimal
    frecuencia: FrecuenciaDatos


# Los repositorios regresan diccionarios con la forma de los objetos del contrato (§5);
# la API los valida con sus modelos de Pydantic antes de responder.
Objeto = dict[str, Any]


class RepositorioHabitos(Protocol):
    def categorias(self, zona: str) -> list[Objeto]: ...

    def evaluar(
        self, usuario: UsuarioActual, zona: str, consulta: ConsultaEvaluacion
    ) -> Objeto: ...

    def listar(
        self,
        usuario: UsuarioActual,
        zona: str,
        fecha: date,
        archivados: bool,
        habito_id: UUID | None = None,
    ) -> list[Objeto]: ...

    def crear(
        self, usuario: UsuarioActual, zona: str, nuevo: NuevoHabito | HabitoDesdeRecomendacion
    ) -> UUID: ...

    def actualizar(
        self, usuario: UsuarioActual, zona: str, habito_id: UUID, cambios: dict[str, Any]
    ) -> bool: ...

    def recomendados(self, zona: str, incluir_inactivas: bool = False) -> list[Objeto]: ...

    def dias_protegidos(
        self, usuario: UsuarioActual, zona: str, habito_id: UUID, desde: date, hasta: date
    ) -> list[date] | None: ...

    def fuentes(self, zona: str) -> list[Objeto]: ...

    def eliminar(
        self, usuario: UsuarioActual, zona: str, habito_id: UUID, ip: str | None
    ) -> None: ...

    def guardar_recomendacion(
        self, admin: UsuarioActual, zona: str, datos: Recomendacion, ip: str | None
    ) -> Objeto: ...


# ---------------------------------------------------------------- check-ins (§6.5)


@dataclass(frozen=True, slots=True)
class NuevoRegistro:
    """Un check-in. El id lo genera la app: reenviarlo no duplica (idempotencia)."""

    id: UUID
    habito_id: UUID
    fecha: date
    cumplido: bool
    valor: Decimal | None = None
    origen: str = "manual"


@dataclass(frozen=True, slots=True)
class DeshacerRegistro:
    """Deshacer un check-in (v1.9): se borra y el día vuelve a estar pendiente."""

    id: UUID
    habito_id: UUID
    fecha: date


@dataclass(frozen=True, slots=True)
class ResultadoRegistro:
    """Resultado de un elemento del lote: la racha nueva, o el error por el que se rechazó."""

    id: UUID
    racha_actual: int | None = None
    error: KaizenError | None = None


class RepositorioRegistros(Protocol):
    def registrar(self, usuario: UsuarioActual, zona: str, registro: NuevoRegistro) -> Objeto: ...

    def registrar_lote(
        self, usuario: UsuarioActual, zona: str, registros: list[NuevoRegistro | DeshacerRegistro]
    ) -> list[ResultadoRegistro]: ...

    def deshacer(
        self, usuario: UsuarioActual, zona: str, habito_id: UUID, registro_id: UUID
    ) -> int: ...

    def historial(
        self, usuario: UsuarioActual, zona: str, habito_id: UUID, desde: date, hasta: date
    ) -> list[Objeto] | None: ...


# ---------------------------------------------------------------- progreso (§6.7)


class RepositorioProgreso(Protocol):
    def datos(
        self, usuario: UsuarioActual, zona: str, desde: date, hasta: date
    ) -> DatosProgreso: ...


# ---------------------------------------------------------------- analítica (§6.8 y §6.10)


class FuenteAnalitica(Protocol):
    """Lo que la API lee de MongoDB (solo lectura). Si no responde: AnaliticaNoDisponible."""

    def panel(self) -> Objeto | None: ...

    def perspectivas(self, usuario_sdn: str, semana: str) -> Objeto | None: ...


class FuenteCluster(Protocol):
    """El estado del clúster: el JSON de `GET /cluster` de Patroni; None si ningún nodo responde."""

    def estado(self) -> Objeto | None: ...


class RepositorioLaboratorio(Protocol):
    def habitos_activos(self, usuario: UsuarioActual, zona: str) -> list[HabitoLaboratorio]: ...


class Seudonimizador(Protocol):
    def usuario(self, usuario_id: UUID) -> str: ...


# ---------------------------------------------------------------- Escalera (§6.6)


class RepositorioEscalera(Protocol):
    def sugerencias(self, usuario: UsuarioActual, zona: str) -> list[Objeto]: ...

    def responder(
        self, usuario: UsuarioActual, zona: str, sugerencia_id: UUID, aceptar: bool
    ) -> Objeto:
        """{"estado", "nivel", "meta_nueva"}. KZ004 -> NoEncontrado; KZ005 -> SugerenciaResuelta."""
        ...

    def escalera(self, usuario: UsuarioActual, zona: str, habito_id: UUID) -> Objeto | None: ...


# ---------------------------------------------------------------- Señales (§6.8)


class RepositorioSenales(Protocol):
    def guardar(
        self, usuario: UsuarioActual, zona: str, fecha: date, animo: int, energia: int
    ) -> Objeto:
        """Reemplaza la del mismo día. Sin consentimiento (KZ008) -> ConsentimientoRequerido."""
        ...

    def consultar(
        self, usuario: UsuarioActual, zona: str, desde: date, hasta: date
    ) -> list[Objeto]: ...


# ---------------------------------------------------------------- Cápsulas (§6.9)


@dataclass(frozen=True, slots=True)
class NuevaCapsula:
    """Una cápsula lista para guardar: el mensaje ya va cifrado (la base nunca ve el texto)."""

    id: UUID
    habito_id: UUID
    mensaje_cifrado: bytes
    llave_version: int
    racha_objetivo: int
    tiene_foto: bool


@dataclass(frozen=True, slots=True)
class CapsulaAbierta:
    """Lo que devuelve sp_abrir_capsula: el mensaje cifrado y con qué versión de llave."""

    mensaje_cifrado: bytes
    llave_version: int
    abierta_en: datetime


class RepositorioCapsulas(Protocol):
    def crear(self, usuario: UsuarioActual, zona: str, capsula: NuevaCapsula) -> Objeto:
        """Hábito ajeno o inexistente -> NoEncontrado; archivado -> HabitoArchivado."""
        ...

    def listar(self, usuario: UsuarioActual, zona: str, estado: str | None) -> list[Objeto]: ...

    def abrir(self, usuario: UsuarioActual, zona: str, capsula_id: UUID) -> CapsulaAbierta:
        """KZ004 -> NoEncontrado; racha insuficiente -> CapsulaSellada(racha, objetivo)."""
        ...


class Cifrador(Protocol):
    """AES-256-GCM con AAD = id de la cápsula (infraestructura/seguridad/cifrado.py)."""

    version: int

    def cifrar(self, mensaje: str, capsula_id: UUID) -> bytes: ...

    def descifrar(self, blob: bytes, capsula_id: UUID) -> str: ...


# ---------------------------------------------------------------- Logros (§6.13)


class RepositorioLogros(Protocol):
    def logros(self, usuario: UsuarioActual, zona: str) -> list[Objeto]:
        """Los 10 logros del catálogo en su orden, obtenidos o no, con su progreso."""
        ...


# ---------------------------------------------------------------- Cuenta (§6.2, ARCO)


@dataclass(frozen=True, slots=True)
class Credenciales:
    """Lo necesario para confirmar la contraseña actual (y contar el intento para el bloqueo)."""

    email: str
    password_hash: str
    intentos_fallidos: int
    bloqueado_hasta: datetime | None


class RepositorioCuenta(Protocol):
    def cuenta(self, usuario: UsuarioActual, zona: str) -> Objeto | None: ...

    def cambiar_nombre(self, usuario: UsuarioActual, zona: str, nombre: str) -> None: ...

    def credenciales(self, usuario: UsuarioActual) -> Credenciales | None: ...

    def registrar_fallo(
        self,
        usuario: UsuarioActual,
        intentos: int,
        bloqueado_hasta: datetime | None,
        accion: str,
        ip: str | None,
    ) -> None: ...

    def cambiar_contrasena(self, usuario: UsuarioActual, password_hash: str, ip: str | None) -> int:
        """Guarda el hash y revoca las sesiones de las DEMÁS familias. Regresa cuántas revocó."""
        ...

    def consentir_senales(self, usuario: UsuarioActual, zona: str) -> None: ...

    def retirar_senales(self, usuario: UsuarioActual, zona: str) -> int:
        """CALL sp_retirar_consentimiento_senales: borra las señales y regresa cuántas."""
        ...

    def exportar(self, usuario: UsuarioActual, zona: str) -> Objeto:
        """Todos los datos del usuario. Las cápsulas abiertas traen `mensaje_cifrado`."""
        ...

    def eliminar(self, usuario: UsuarioActual, ip: str | None) -> None: ...


# ---------------------------------------------------------------- Administración (§6.10)


@dataclass(frozen=True, slots=True)
class FiltroUsuarios:
    """Filtros de GET /admin/usuarios. El correo se busca exacto, por su HMAC."""

    region: str | None = None
    rol: str | None = None
    suspendido: bool | None = None
    email_hmac: str | None = None
    pagina: int = 1
    por_pagina: int = 20


class RepositorioAdmin(Protocol):
    def usuarios(self, admin: UsuarioActual, filtro: FiltroUsuarios) -> tuple[list[Objeto], int]:
        """(la página de v_usuario_admin, total de usuarios que cumplen el filtro)."""
        ...

    def usuario(self, admin: UsuarioActual, usuario_id: UUID) -> Objeto | None: ...

    def suspender(
        self,
        admin: UsuarioActual,
        usuario_id: UUID,
        suspender: bool,
        motivo: str | None,
        ip: str | None,
    ) -> None:
        """CALL sp_admin_suspender_usuario: KZ010 (a sí mismo o a otro admin), KZ004, KZ011."""
        ...

    def metricas_region(self, admin: UsuarioActual) -> list[Objeto]: ...

    def categorias_activas(self, admin: UsuarioActual) -> int: ...

    # ---- catálogo: categorías, subcategorías y referencias científicas

    def catalogo(self, admin: UsuarioActual) -> list[Objeto]:
        """El árbol de /categorias con `activa`, incluidas las inactivas."""
        ...

    def crear_categoria(self, admin: UsuarioActual, nombre: str, ip: str | None) -> Objeto: ...

    def actualizar_categoria(
        self,
        admin: UsuarioActual,
        categoria_id: UUID,
        nombre: str | None,
        activa: bool | None,
        ip: str | None,
    ) -> Objeto: ...

    def crear_subcategoria(
        self,
        admin: UsuarioActual,
        categoria_id: UUID,
        nombre: str,
        sentido: str,
        unidades: list[str],
        ip: str | None,
    ) -> Objeto: ...

    def actualizar_subcategoria(
        self,
        admin: UsuarioActual,
        subcategoria_id: UUID,
        nombre: str | None,
        activa: bool | None,
        ip: str | None,
    ) -> Objeto: ...

    def guardar_referencia(
        self, admin: UsuarioActual, subcategoria_id: UUID, referencia: Objeto, ip: str | None
    ) -> Objeto:
        """Alta o cambio (una por subcategoría). Subcategoría inexistente -> NoEncontrado."""
        ...
