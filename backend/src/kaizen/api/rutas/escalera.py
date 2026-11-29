"""Escalera Kaizen (F1, contrato v1.9, §6.6): sugerencias, respuesta y la escalera de un hábito."""

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends

from kaizen.api.dependencias import servicio_escalera, usuario_actual, zona_horaria
from kaizen.api.esquemas.escalera import (
    EscaleraHabito,
    RespuestaSugerencia,
    SolicitudRespuesta,
    Sugerencia,
)
from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.aplicacion.servicios.escalera import ServicioEscalera

router = APIRouter(tags=["escalera"])

Usuario = Annotated[UsuarioActual, Depends(usuario_actual)]
ZonaHoraria = Annotated[str, Depends(zona_horaria)]
Servicio = Annotated[ServicioEscalera, Depends(servicio_escalera)]


@router.get("/escalera/sugerencias", response_model=list[Sugerencia])
def sugerencias(usuario: Usuario, zona: ZonaHoraria, servicio: Servicio) -> list[Objeto]:
    """Las sugerencias pendientes (subir, bajar o bajar al máximo)."""
    return servicio.sugerencias(usuario, zona)


@router.post("/escalera/sugerencias/{sugerencia_id}/respuesta", response_model=RespuestaSugerencia)
def responder(
    sugerencia_id: UUID,
    datos: SolicitudRespuesta,
    usuario: Usuario,
    zona: ZonaHoraria,
    servicio: Servicio,
) -> Objeto:
    """Aceptar abre el nivel siguiente; rechazar ("Mantener") no cambia la meta."""
    return servicio.responder(usuario, zona, sugerencia_id, datos.aceptar)


@router.get("/habitos/{habito_id}/escalera", response_model=EscaleraHabito)
def escalera_de_habito(
    habito_id: UUID, usuario: Usuario, zona: ZonaHoraria, servicio: Servicio
) -> Objeto:
    """Pantalla 06: niveles, sugerencia pendiente, zona científica e historial."""
    return servicio.escalera(usuario, zona, habito_id)
