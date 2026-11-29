"""Administración (contrato v1.9, §6.10): usuarios, métricas, clúster, recomendaciones y analítica.

Dos barreras: el rol del token (aquí, 403) y el procedimiento de la base, que vuelve a
comprobar que quien llama es admin activo (KZ010) y deja todo en la bitácora.
"""

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Path, Query

from kaizen.api.dependencias import (
    ip_cliente,
    servicio_admin,
    servicio_analitica,
    servicio_habitos,
    usuario_actual,
    zona_horaria,
)
from kaizen.api.esquemas.admin import (
    Metricas,
    PaginaUsuarios,
    Region,
    Rol,
    SolicitudSuspension,
    UsuarioAdmin,
)
from kaizen.api.esquemas.analitica import PanelAnalitica
from kaizen.api.esquemas.habitos import RecomendacionAdmin, SolicitudRecomendacion
from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.aplicacion.servicios.admin import ServicioAdmin
from kaizen.aplicacion.servicios.analitica import ServicioAnalitica
from kaizen.aplicacion.servicios.habitos import ServicioHabitos

router = APIRouter(prefix="/admin", tags=["admin"])

Usuario = Annotated[UsuarioActual, Depends(usuario_actual)]
ZonaHoraria = Annotated[str, Depends(zona_horaria)]
Servicio = Annotated[ServicioHabitos, Depends(servicio_habitos)]
Clave = Annotated[str, Path(pattern=r"^[a-z_0-9]{3,40}$")]
Admin = Annotated[ServicioAdmin, Depends(servicio_admin)]
Ip = Annotated[str | None, Depends(ip_cliente)]


@router.get("/usuarios", response_model=PaginaUsuarios)
def usuarios(
    usuario: Usuario,
    servicio: Admin,
    region: Region | None = None,
    rol: Rol | None = None,
    suspendido: bool | None = None,
    email: Annotated[str | None, Query(min_length=3, max_length=254)] = None,
    pagina: Annotated[int, Query(ge=1)] = 1,
    por_pagina: Annotated[int, Query(ge=1, le=100)] = 20,
) -> Objeto:
    """Usuarios con nombre y correo enmascarados. `email` busca solo la coincidencia exacta."""
    return servicio.usuarios(usuario, region, rol, suspendido, email, pagina, por_pagina)


@router.patch("/usuarios/{usuario_id}", response_model=UsuarioAdmin)
def suspender(
    usuario_id: UUID, datos: SolicitudSuspension, usuario: Usuario, servicio: Admin, ip: Ip
) -> Objeto:
    """Suspender (con motivo) cierra todas sus sesiones. A sí mismo o a otro admin: 403."""
    return servicio.suspender(usuario, usuario_id, datos.suspendido, datos.motivo, ip)


@router.get("/metricas", response_model=Metricas)
def metricas(usuario: Usuario, servicio: Admin) -> Objeto:
    """Resumen general y, por región y categoría, solo grupos de 5 usuarios o más."""
    return servicio.metricas(usuario)


@router.get("/cluster")
def cluster(usuario: Usuario, servicio: Admin) -> Objeto:
    """Pendiente (B7): responde 503 servicio-no-disponible y el panel oculta la tarjeta."""
    return servicio.cluster(usuario)


@router.get("/recomendaciones", response_model=list[RecomendacionAdmin])
def recomendaciones(usuario: Usuario, zona: ZonaHoraria, servicio: Servicio) -> list[Objeto]:
    """Todas las recomendaciones, también las inactivas."""
    return servicio.recomendaciones_admin(usuario, zona)


@router.put("/recomendaciones/{clave}", response_model=RecomendacionAdmin)
def guardar_recomendacion(
    clave: Clave,
    datos: SolicitudRecomendacion,
    usuario: Usuario,
    zona: ZonaHoraria,
    servicio: Servicio,
    ip: Ip,
) -> Objeto:
    """Alta o cambio por clave. activo=false la oculta de /habitos/recomendados."""
    return servicio.guardar_recomendacion(usuario, zona, datos.a_recomendacion(clave), ip)


@router.get("/analitica", response_model=PanelAnalitica)
def analitica(
    usuario: Usuario, servicio: Annotated[ServicioAnalitica, Depends(servicio_analitica)]
) -> Objeto:
    """Todo el panel (resumen, I1-I8 y estado del ETL) tal como lo deja el ETL en MongoDB."""
    return servicio.panel(usuario)
