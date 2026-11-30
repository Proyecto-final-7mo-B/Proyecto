"""GET /logros (contrato v1.9, §6.13): el catálogo de logros con lo que lleva el usuario."""

from typing import Annotated

from fastapi import APIRouter, Depends

from kaizen.api.dependencias import servicio_logros, usuario_actual, zona_horaria
from kaizen.api.esquemas.logros import Logro
from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.aplicacion.servicios.logros import ServicioLogros

router = APIRouter(tags=["logros"])


@router.get("/logros", response_model=list[Logro])
def logros(
    usuario: Annotated[UsuarioActual, Depends(usuario_actual)],
    zona: Annotated[str, Depends(zona_horaria)],
    servicio: Annotated[ServicioLogros, Depends(servicio_logros)],
) -> list[Objeto]:
    """Los 10 logros en su orden, obtenidos o no."""
    return servicio.logros(usuario, zona)
