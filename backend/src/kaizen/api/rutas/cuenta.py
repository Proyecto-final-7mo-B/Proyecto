"""La cuenta del usuario (contrato v1.9, §6.2): ver, rectificar, contraseña, consentimiento,
descargar sus datos y borrar la cuenta (derechos ARCO de la LFPDPPP).

Todas las respuestas llevan `Cache-Control: no-store`: son datos personales.
"""

from datetime import datetime
from typing import Annotated, Any

from fastapi import APIRouter, Depends, Response, status
from fastapi.encoders import jsonable_encoder
from fastapi.responses import JSONResponse

from kaizen.api.dependencias import ip_cliente, servicio_cuenta, usuario_actual, zona_horaria
from kaizen.api.esquemas.cuenta import (
    Consentimientos,
    Cuenta,
    SolicitudConsentimientos,
    SolicitudContrasena,
    SolicitudEliminar,
    SolicitudNombre,
)
from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.aplicacion.servicios.analitica import instante
from kaizen.aplicacion.servicios.cuenta import ServicioCuenta

router = APIRouter(prefix="/cuenta", tags=["cuenta"])

Usuario = Annotated[UsuarioActual, Depends(usuario_actual)]
ZonaHoraria = Annotated[str, Depends(zona_horaria)]
Servicio = Annotated[ServicioCuenta, Depends(servicio_cuenta)]
Ip = Annotated[str | None, Depends(ip_cliente)]
SIN_CACHE = {"Cache-Control": "no-store"}


def _sin_cache(response: Response) -> None:
    response.headers.update(SIN_CACHE)


SinCache = Depends(_sin_cache)


@router.get("", response_model=Cuenta, dependencies=[SinCache])
def ver(usuario: Usuario, zona: ZonaHoraria, servicio: Servicio) -> Objeto:
    return servicio.ver(usuario, zona)


@router.patch("", response_model=Cuenta, dependencies=[SinCache])
def cambiar_nombre(
    datos: SolicitudNombre, usuario: Usuario, zona: ZonaHoraria, servicio: Servicio
) -> Objeto:
    """Rectificación: solo el nombre."""
    return servicio.cambiar_nombre(usuario, zona, datos.nombre)


@router.put("/contrasena", status_code=status.HTTP_204_NO_CONTENT)
def cambiar_contrasena(
    datos: SolicitudContrasena, usuario: Usuario, servicio: Servicio, ip: Ip
) -> Response:
    """Pide la actual. Cierra las demás sesiones; la de este dispositivo sigue abierta."""
    servicio.cambiar_contrasena(usuario, datos.actual, datos.nueva, ip)
    return Response(status_code=status.HTTP_204_NO_CONTENT, headers=SIN_CACHE)


@router.put("/consentimientos", response_model=Consentimientos, dependencies=[SinCache])
def consentimientos(
    datos: SolicitudConsentimientos, usuario: Usuario, zona: ZonaHoraria, servicio: Servicio
) -> Objeto:
    """`false` es la oposición: borra las señales guardadas y ya no se pueden registrar."""
    return servicio.consentimientos(usuario, zona, datos.senales)


@router.get("/datos")
def descargar_datos(usuario: Usuario, zona: ZonaHoraria, servicio: Servicio) -> JSONResponse:
    """Acceso y portabilidad: un JSON con todo lo del usuario, para guardarlo como archivo."""
    datos: Any = jsonable_encoder(
        servicio.exportar(usuario, zona), custom_encoder={datetime: instante}
    )
    return JSONResponse(
        datos,
        headers=SIN_CACHE | {"Content-Disposition": 'attachment; filename="kaizen-mis-datos.json"'},
    )


@router.delete("", status_code=status.HTTP_204_NO_CONTENT)
def eliminar(datos: SolicitudEliminar, usuario: Usuario, servicio: Servicio, ip: Ip) -> Response:
    """Cancelación: borra la cuenta y todo lo suyo. No se puede deshacer."""
    servicio.eliminar(usuario, datos.contrasena, ip)
    return Response(status_code=status.HTTP_204_NO_CONTENT, headers=SIN_CACHE)
