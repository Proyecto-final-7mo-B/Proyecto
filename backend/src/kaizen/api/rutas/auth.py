"""Rutas de /auth (contrato v1.9, §2.1 y §6.1): registro, login, renovar, salir y recuperar."""

from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Depends, Response, status

from kaizen.api.dependencias import ip_cliente, servicio_auth, usuario_actual, zona_horaria
from kaizen.api.esquemas.auth import (
    RespuestaRecuperacion,
    RespuestaTokens,
    SolicitudLogin,
    SolicitudRecuperacion,
    SolicitudRegistro,
    SolicitudRenovacion,
    SolicitudRestablecer,
    UsuarioResumen,
)
from kaizen.aplicacion.puertos import UsuarioActual
from kaizen.aplicacion.servicios.autenticacion import DatosRegistro, ServicioAutenticacion
from kaizen.infraestructura.seguridad.tokens import ParTokens

router = APIRouter(prefix="/auth", tags=["auth"])

AVISO_RECUPERACION = "Si el correo está registrado, te enviamos un enlace."
Servicio = Annotated[ServicioAutenticacion, Depends(servicio_auth)]
Ip = Annotated[str | None, Depends(ip_cliente)]
ZonaHoraria = Annotated[str, Depends(zona_horaria)]


def tokens(par: ParTokens, usuario: UsuarioResumen) -> RespuestaTokens:
    return RespuestaTokens(
        token_acceso=par.acceso,
        token_renovacion=par.renovacion,
        expira_en=par.expira_en,
        usuario=usuario,
    )


@router.post("/login", response_model=RespuestaTokens)
def login(
    datos: SolicitudLogin, response: Response, servicio: Servicio, ip: Ip, _zona: ZonaHoraria
) -> RespuestaTokens:
    response.headers["Cache-Control"] = "no-store"
    sesion = servicio.iniciar_sesion(datos.email, datos.contrasena, ip)
    c = sesion.cuenta
    return tokens(
        sesion.par,
        UsuarioResumen(id=c.id, nombre=c.nombre, rol=c.rol, region=c.region),  # type: ignore[arg-type]
    )


@router.post("/renovar", response_model=RespuestaTokens)
def renovar(
    datos: SolicitudRenovacion, response: Response, servicio: Servicio, ip: Ip, _zona: ZonaHoraria
) -> RespuestaTokens:
    """Par nuevo de tokens. El de renovación usado queda revocado (rotación)."""
    response.headers["Cache-Control"] = "no-store"
    s = servicio.renovar(datos.token_renovacion, ip)
    return tokens(
        s.par,
        UsuarioResumen(id=s.usuario_id, nombre=s.nombre, rol=s.rol, region=s.region),  # type: ignore[arg-type]
    )


@router.post("/salir", status_code=status.HTTP_204_NO_CONTENT)
def salir(
    datos: SolicitudRenovacion,
    usuario: Annotated[UsuarioActual, Depends(usuario_actual)],
    servicio: Servicio,
    ip: Ip,
    _zona: ZonaHoraria,
) -> Response:
    """Cierra la sesión: el token de renovación ya no sirve para renovar."""
    servicio.cerrar_sesion(usuario.id, datos.token_renovacion, ip)
    return Response(status_code=status.HTTP_204_NO_CONTENT, headers={"Cache-Control": "no-store"})


@router.post("/registro", response_model=RespuestaTokens, status_code=status.HTTP_201_CREATED)
def registro(
    datos: SolicitudRegistro, response: Response, servicio: Servicio, ip: Ip, _zona: ZonaHoraria
) -> RespuestaTokens:
    """Crea la cuenta y deja la sesión iniciada. Si el correo ya existe: 409 genérico."""
    response.headers["Cache-Control"] = "no-store"
    sesion = servicio.registrar(
        DatosRegistro(
            datos.nombre,
            datos.email,
            datos.contrasena,
            datos.pais,
            datos.estado,
            datos.consiente_senales,
        ),
        ip,
    )
    c = sesion.cuenta
    return tokens(
        sesion.par,
        UsuarioResumen(id=c.id, nombre=c.nombre, rol="usuario", region=c.region),
    )


@router.post(
    "/recuperar", response_model=RespuestaRecuperacion, status_code=status.HTTP_202_ACCEPTED
)
def recuperar(
    datos: SolicitudRecuperacion, tareas: BackgroundTasks, servicio: Servicio, ip: Ip
) -> RespuestaRecuperacion:
    """Siempre 202 y el mismo texto, exista o no la cuenta. El correo sale en segundo plano."""
    correo = servicio.solicitar_recuperacion(datos.email, ip)
    if correo is not None:
        tareas.add_task(servicio.enviar_recuperacion, correo)  # después de responder
    return RespuestaRecuperacion(detalle=AVISO_RECUPERACION)


@router.post("/restablecer", status_code=status.HTTP_204_NO_CONTENT)
def restablecer(datos: SolicitudRestablecer, servicio: Servicio, ip: Ip) -> Response:
    """Contraseña nueva con el enlace del correo. Cierra todas las sesiones de la cuenta."""
    servicio.restablecer(datos.token, datos.nueva, ip)
    return Response(status_code=status.HTTP_204_NO_CONTENT, headers={"Cache-Control": "no-store"})
