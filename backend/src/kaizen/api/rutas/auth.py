"""Rutas de /auth (contrato v1.9, §2.1 y §6.1): login, renovar y salir."""

from typing import Annotated

from fastapi import APIRouter, Depends, Response, status

from kaizen.api.dependencias import ip_cliente, servicio_auth, usuario_actual, zona_horaria
from kaizen.api.esquemas.auth import (
    RespuestaTokens,
    SolicitudLogin,
    SolicitudRenovacion,
    UsuarioResumen,
)
from kaizen.aplicacion.puertos import UsuarioActual
from kaizen.aplicacion.servicios.autenticacion import ServicioAutenticacion
from kaizen.infraestructura.seguridad.tokens import ParTokens

router = APIRouter(prefix="/auth", tags=["auth"])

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
