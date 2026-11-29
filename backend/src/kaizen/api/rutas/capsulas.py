"""Cápsulas del tiempo (F3, contrato v1.9, §6.9): sellar, listar y abrir."""

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, status

from kaizen.api.dependencias import servicio_capsulas, usuario_actual, zona_horaria
from kaizen.api.esquemas.capsulas import Capsula, CapsulaAbierta, Estado, SolicitudCapsula
from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.aplicacion.servicios.capsulas import ServicioCapsulas

router = APIRouter(tags=["capsulas"])

Usuario = Annotated[UsuarioActual, Depends(usuario_actual)]
ZonaHoraria = Annotated[str, Depends(zona_horaria)]
Servicio = Annotated[ServicioCapsulas, Depends(servicio_capsulas)]


@router.post("/capsulas", response_model=Capsula, status_code=status.HTTP_201_CREATED)
def crear(
    datos: SolicitudCapsula, usuario: Usuario, zona: ZonaHoraria, servicio: Servicio
) -> Objeto:
    """Sella un mensaje que se abre al llegar a la racha objetivo (7, 30 o 66 días)."""
    return servicio.crear(
        usuario, zona, datos.habito_id, datos.mensaje, datos.racha_objetivo, datos.tiene_foto
    )


@router.get("/capsulas", response_model=list[Capsula])
def listar(
    usuario: Usuario, zona: ZonaHoraria, servicio: Servicio, estado: Estado | None = None
) -> list[Objeto]:
    """Las cápsulas del usuario, de la más nueva a la más vieja (nunca con el mensaje)."""
    return servicio.listar(usuario, zona, estado)


@router.post("/capsulas/{capsula_id}/abrir", response_model=CapsulaAbierta)
def abrir(capsula_id: UUID, usuario: Usuario, zona: ZonaHoraria, servicio: Servicio) -> Objeto:
    """Devuelve el mensaje si la racha ya llegó; si no, 409 capsula-sellada con la racha."""
    return servicio.abrir(usuario, zona, capsula_id)
