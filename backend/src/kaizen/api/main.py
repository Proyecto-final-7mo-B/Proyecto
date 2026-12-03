"""Ensambla la aplicación: aquí se conectan los adaptadores reales con los servicios.

Arranque local (desde backend/, con .env):  uvicorn kaizen.api.main:crear_app --factory --reload
"""

import logging
from collections.abc import AsyncIterator, Awaitable, Callable
from contextlib import asynccontextmanager
from dataclasses import dataclass, fields

from fastapi import FastAPI, Request, Response

from kaizen.api.errores import registrar_manejadores
from kaizen.api.rutas import (
    admin,
    auth,
    capsulas,
    categorias,
    cuenta,
    escalera,
    fuentes,
    habitos,
    laboratorio,
    logros,
    progreso,
    registros,
    salud,
    senales,
)
from kaizen.aplicacion.servicios.admin import ServicioAdmin
from kaizen.aplicacion.servicios.analitica import ServicioAnalitica
from kaizen.aplicacion.servicios.autenticacion import ServicioAutenticacion
from kaizen.aplicacion.servicios.capsulas import ServicioCapsulas
from kaizen.aplicacion.servicios.cuenta import ServicioCuenta
from kaizen.aplicacion.servicios.escalera import ServicioEscalera
from kaizen.aplicacion.servicios.habitos import ServicioHabitos
from kaizen.aplicacion.servicios.logros import ServicioLogros
from kaizen.aplicacion.servicios.progreso import ServicioProgreso
from kaizen.aplicacion.servicios.registros import ServicioRegistros
from kaizen.aplicacion.servicios.senales import ServicioSenales
from kaizen.config import Configuracion
from kaizen.infraestructura.seguridad.tokens import EmisorTokens

PREFIJO = "/api/v1"
SiguienteMiddleware = Callable[[Request], Awaitable[Response]]
log = logging.getLogger("kaizen.api")


@dataclass(frozen=True, slots=True)
class Servicios:
    """Todos los casos de uso de la API. Para agregar uno: un campo aquí y su dependencia."""

    auth: ServicioAutenticacion
    habitos: ServicioHabitos
    registros: ServicioRegistros
    progreso: ServicioProgreso
    analitica: ServicioAnalitica
    escalera: ServicioEscalera
    senales: ServicioSenales
    capsulas: ServicioCapsulas
    logros: ServicioLogros
    cuenta: ServicioCuenta
    admin: ServicioAdmin


def construir_app(
    servicios: Servicios,
    emisor: EmisorTokens,
    revisar_base: Callable[[], bool],
    zona_defecto: str = "America/Mexico_City",
    revisar_primario: Callable[[], bool] | None = None,
) -> FastAPI:
    """Crea la app con las piezas que se le pasen (las pruebas pasan piezas falsas)."""
    app = FastAPI(title="Kaizen API", version="1.17.0")
    for campo in fields(servicios):  # app.state.servicio_auth, app.state.servicio_habitos, …
        setattr(app.state, f"servicio_{campo.name}", getattr(servicios, campo.name))
    app.state.emisor = emisor  # verifica los tokens de acceso de cada petición
    app.state.revisar_base = revisar_base
    app.state.revisar_primario = revisar_primario or revisar_base
    app.state.zona_defecto = zona_defecto
    registrar_manejadores(app)

    @app.middleware("http")
    async def cabeceras_seguridad(peticion: Request, siguiente: SiguienteMiddleware) -> Response:
        """nosniff en todas las respuestas, también si la API se usa sin Nginx delante
        (hallazgo de OWASP ZAP, 1-dic)."""
        respuesta = await siguiente(peticion)
        respuesta.headers.setdefault("X-Content-Type-Options", "nosniff")
        return respuesta

    for modulo in (
        salud,
        auth,
        cuenta,
        categorias,
        habitos,
        escalera,
        registros,
        progreso,
        senales,
        capsulas,
        logros,
        laboratorio,
        fuentes,
        admin,
    ):
        app.include_router(modulo.router, prefix=PREFIJO)
    return app


def crear_app() -> FastAPI:  # pragma: no cover - se prueba en integración con la base real
    """Fábrica para uvicorn: conecta PostgreSQL, MongoDB y la criptografía."""
    from kaizen.aplicacion.puertos import FuenteAnalitica, FuenteCluster
    from kaizen.infraestructura.correo.smtp import EnviadorSmtp
    from kaizen.infraestructura.mongo.analitica import (
        BASE,
        FuenteAnaliticaMongo,
        FuenteApagada,
        crear_cliente,
    )
    from kaizen.infraestructura.patroni import ClusterApagado, FuenteClusterPatroni, separar_urls
    from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo, crear_pool
    from kaizen.infraestructura.postgres.repositorio_admin import RepositorioAdminPg
    from kaizen.infraestructura.postgres.repositorio_auth import RepositorioAuthPg
    from kaizen.infraestructura.postgres.repositorio_capsulas import RepositorioCapsulasPg
    from kaizen.infraestructura.postgres.repositorio_cuenta import RepositorioCuentaPg
    from kaizen.infraestructura.postgres.repositorio_escalera import RepositorioEscaleraPg
    from kaizen.infraestructura.postgres.repositorio_habitos import RepositorioHabitosPg
    from kaizen.infraestructura.postgres.repositorio_laboratorio import RepositorioLaboratorioPg
    from kaizen.infraestructura.postgres.repositorio_logros import RepositorioLogrosPg
    from kaizen.infraestructura.postgres.repositorio_progreso import RepositorioProgresoPg
    from kaizen.infraestructura.postgres.repositorio_registros import RepositorioRegistrosPg
    from kaizen.infraestructura.postgres.repositorio_senales import RepositorioSenalesPg
    from kaizen.infraestructura.seguridad.cifrado import CifradorCapsulas
    from kaizen.infraestructura.seguridad.contrasenas import HasherContrasenas
    from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac

    cfg = Configuracion()  # type: ignore[call-arg]  # los valores vienen del entorno
    pool = crear_pool(cfg)
    uow = UnidadDeTrabajo(pool, cfg.zona_horaria_defecto)
    emisor = EmisorTokens(cfg.jwt_llave_privada.get_secret_value(), cfg.jwt_kid)
    servicio = ServicioAutenticacion(
        RepositorioAuthPg(uow),
        HasherContrasenas(),
        GeneradorHmac(cfg.email_hmac_key.get_secret_value()),
        emisor,
        enviador=EnviadorSmtp(
            cfg.smtp_host,
            cfg.smtp_puerto,
            cfg.smtp_remitente,
            cfg.smtp_tls,
            cfg.smtp_usuario,
            cfg.smtp_contrasena.get_secret_value(),
        ),
        url_restablecer=cfg.url_restablecer,
    )
    cliente_mongo = None
    fuente: FuenteAnalitica = FuenteApagada()
    seudonimos = GeneradorHmac("00" * 32)  # no se usa: con FuenteApagada todo responde 503
    if cfg.mongo_api_password is None or cfg.analitica_hmac_key is None:
        log.warning("Falta KAIZEN_MONGO_API_PASSWORD o KAIZEN_ANALITICA_HMAC_KEY: analítica en 503")
    else:
        cliente_mongo = crear_cliente(cfg.mongo_url, cfg.mongo_api_password.get_secret_value())
        fuente = FuenteAnaliticaMongo(cliente_mongo[BASE])
        seudonimos = GeneradorHmac(cfg.analitica_hmac_key.get_secret_value())
    fuente_cluster: FuenteCluster = ClusterApagado()
    if urls_patroni := separar_urls(cfg.patroni_urls):
        fuente_cluster = FuenteClusterPatroni(
            urls_patroni, cfg.patroni_ca, cfg.patroni_cert, cfg.patroni_key
        )
    else:
        log.warning("Falta KAIZEN_PATRONI_URLS: /admin/cluster en 503")
    cifrador = CifradorCapsulas.desde_hex(cfg.capsula_key_v1.get_secret_value())
    analitica = ServicioAnalitica(fuente, RepositorioLaboratorioPg(uow), seudonimos)
    servicios = Servicios(
        auth=servicio,
        habitos=ServicioHabitos(RepositorioHabitosPg(uow)),
        registros=ServicioRegistros(RepositorioRegistrosPg(uow)),
        progreso=ServicioProgreso(RepositorioProgresoPg(uow)),
        analitica=analitica,
        escalera=ServicioEscalera(RepositorioEscaleraPg(uow)),
        senales=ServicioSenales(RepositorioSenalesPg(uow)),
        capsulas=ServicioCapsulas(RepositorioCapsulasPg(uow), cifrador),
        logros=ServicioLogros(RepositorioLogrosPg(uow)),
        cuenta=ServicioCuenta(RepositorioCuentaPg(uow), HasherContrasenas(), cifrador),
        admin=ServicioAdmin(
            RepositorioAdminPg(uow),
            GeneradorHmac(cfg.email_hmac_key.get_secret_value()),
            analitica,
            cluster=fuente_cluster,
        ),
    )
    app = construir_app(
        servicios,
        emisor,
        uow.base_disponible,
        cfg.zona_horaria_defecto,
        revisar_primario=uow.es_primario,
    )

    @asynccontextmanager
    async def ciclo(_: FastAPI) -> AsyncIterator[None]:
        yield
        pool.close()
        if cliente_mongo is not None:
            cliente_mongo.close()

    app.router.lifespan_context = ciclo
    return app
