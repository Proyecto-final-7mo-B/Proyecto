"""Señales diarias de ánimo y energía (F2, contrato v1.9, §6.8)."""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends

from kaizen.api.dependencias import servicio_senales, usuario_actual, zona_horaria
from kaizen.api.esquemas.senales import Senal, SolicitudSenal
from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.aplicacion.servicios.senales import ServicioSenales

router = APIRouter(tags=["senales"])

Usuario = Annotated[UsuarioActual, Depends(usuario_actual)]
ZonaHoraria = Annotated[str, Depends(zona_horaria)]
Servicio = Annotated[ServicioSenales, Depends(servicio_senales)]


@router.post("/senales", response_model=Senal)
def guardar(
    datos: SolicitudSenal, usuario: Usuario, zona: ZonaHoraria, servicio: Servicio
) -> Objeto:
    """Guarda el ánimo y la energía de un día. Si ya había una señal ese día, la reemplaza."""
    return servicio.guardar(usuario, zona, datos.fecha, datos.animo, datos.energia)


@router.get("/senales", response_model=list[Senal])
def consultar(
    desde: date, hasta: date, usuario: Usuario, zona: ZonaHoraria, servicio: Servicio
) -> list[Objeto]:
    """Las señales de un rango de días (máximo 366), de la más antigua a la más nueva."""
    return servicio.consultar(usuario, zona, desde, hasta)
