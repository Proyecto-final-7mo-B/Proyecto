"""GET /progreso (contrato v1.9, §6.7): calendario de Hoy, Progreso y Mi semana."""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends

from kaizen.api.dependencias import servicio_progreso, usuario_actual, zona_horaria
from kaizen.api.esquemas.progreso import Periodo, Progreso
from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.aplicacion.servicios.progreso import ServicioProgreso

router = APIRouter(tags=["progreso"])


@router.get("/progreso", response_model=Progreso)
def progreso(
    usuario: Annotated[UsuarioActual, Depends(usuario_actual)],
    zona: Annotated[str, Depends(zona_horaria)],
    servicio: Annotated[ServicioProgreso, Depends(servicio_progreso)],
    periodo: Periodo = "semana",
    fecha: date | None = None,
) -> Objeto:
    """Cumplimiento del periodo que contiene `fecha` (el "hoy" del usuario: de ayer a mañana)."""
    return servicio.progreso(usuario, zona, periodo, fecha)
