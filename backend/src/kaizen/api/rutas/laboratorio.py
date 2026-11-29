"""GET /laboratorio/perspectivas (contrato v1.8, §6.8): el Laboratorio personal (F2)."""

from typing import Annotated

from fastapi import APIRouter, Depends

from kaizen.api.dependencias import servicio_analitica, usuario_actual, zona_horaria
from kaizen.api.esquemas.analitica import Perspectivas, Semana
from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.aplicacion.servicios.analitica import ServicioAnalitica

router = APIRouter(prefix="/laboratorio", tags=["laboratorio"])


@router.get("/perspectivas", response_model=Perspectivas)
def perspectivas(
    usuario: Annotated[UsuarioActual, Depends(usuario_actual)],
    zona: Annotated[str, Depends(zona_horaria)],
    servicio: Annotated[ServicioAnalitica, Depends(servicio_analitica)],
    semana: Semana = None,
) -> Objeto:
    """Asociaciones (no causas) de la semana ISO; sin semana, la última completa."""
    return servicio.perspectivas(usuario, zona, semana)
