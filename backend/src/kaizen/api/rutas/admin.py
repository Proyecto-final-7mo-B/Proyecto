"""Administración (contrato v1.9, §6.10): usuarios, métricas, clúster, recomendaciones y analítica.

Dos barreras: el rol del token (aquí, 403) y el procedimiento de la base, que vuelve a
comprobar que quien llama es admin activo (KZ010) y deja todo en la bitácora.
"""

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Path, Query, Response, status

from kaizen.api.dependencias import (
    ip_cliente,
    servicio_admin,
    servicio_analitica,
    servicio_habitos,
    usuario_actual,
    zona_horaria,
)
from kaizen.api.esquemas.admin import (
    CambioCatalogo,
    CategoriaAdmin,
    CategoriaArbolAdmin,
    Metricas,
    PaginaUsuarios,
    Region,
    Rol,
    SolicitudCategoria,
    SolicitudReferencia,
    SolicitudSubcategoria,
    SolicitudSuspension,
    SubcategoriaAdmin,
    UsuarioAdmin,
)
from kaizen.api.esquemas.analitica import PanelAnalitica
from kaizen.api.esquemas.habitos import RecomendacionAdmin, Referencia, SolicitudRecomendacion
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


@router.get("/categorias", response_model=list[CategoriaArbolAdmin])
def catalogo(usuario: Usuario, servicio: Admin) -> list[Objeto]:
    """El árbol de /categorias con `activa`, también las categorías y subcategorías inactivas."""
    return servicio.catalogo(usuario)


@router.post("/categorias", response_model=CategoriaAdmin, status_code=status.HTTP_201_CREATED)
def crear_categoria(datos: SolicitudCategoria, usuario: Usuario, servicio: Admin, ip: Ip) -> Objeto:
    return servicio.crear_categoria(usuario, datos.nombre, ip)


@router.patch("/categorias/{categoria_id}", response_model=CategoriaAdmin)
def actualizar_categoria(
    categoria_id: UUID, datos: CambioCatalogo, usuario: Usuario, servicio: Admin, ip: Ip
) -> Objeto:
    """Cambiar el nombre o desactivarla (activa=false la esconde de /categorias)."""
    return servicio.actualizar_categoria(usuario, categoria_id, datos.nombre, datos.activa, ip)


@router.post(
    "/categorias/{categoria_id}/subcategorias",
    response_model=SubcategoriaAdmin,
    status_code=status.HTTP_201_CREATED,
)
def crear_subcategoria(
    categoria_id: UUID, datos: SolicitudSubcategoria, usuario: Usuario, servicio: Admin, ip: Ip
) -> Objeto:
    """Nace sin referencia científica y con unidades sin conversión."""
    return servicio.crear_subcategoria(
        usuario, categoria_id, datos.nombre, datos.sentido, datos.unidades, ip
    )


@router.patch("/subcategorias/{subcategoria_id}", response_model=SubcategoriaAdmin)
def actualizar_subcategoria(
    subcategoria_id: UUID, datos: CambioCatalogo, usuario: Usuario, servicio: Admin, ip: Ip
) -> Objeto:
    return servicio.actualizar_subcategoria(
        usuario, subcategoria_id, datos.nombre, datos.activa, ip
    )


@router.put("/subcategorias/{subcategoria_id}/referencia", response_model=Referencia)
def guardar_referencia(
    subcategoria_id: UUID, datos: SolicitudReferencia, usuario: Usuario, servicio: Admin, ip: Ip
) -> Objeto:
    """Alta o cambio del rango científico. La cita obliga a capturar la fuente (F##)."""
    return servicio.guardar_referencia(usuario, subcategoria_id, datos.model_dump(), ip)


@router.get("/cluster")
def cluster(usuario: Usuario, servicio: Admin) -> Objeto:
    """Estado del clúster de Patroni (v1.10). 503 servicio-no-disponible si ningún nodo responde."""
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


@router.get(
    "/analitica/graficas/{codigo}",
    response_class=Response,
    responses={200: {"content": {"image/png": {}}, "description": "La gráfica como PNG"}},
)
def grafica(
    usuario: Usuario,
    servicio: Annotated[ServicioAnalitica, Depends(servicio_analitica)],
    codigo: Annotated[str, Path(pattern=r"^I[1-9]$")],
) -> Response:
    """La gráfica de Matplotlib de un indicador (v1.11): las mismas clases del ETL, con los datos
    del panel. 404 si no hay ese indicador; 503 si la analítica no responde."""
    return Response(
        content=servicio.grafica(usuario, codigo),
        media_type="image/png",
        headers={"Cache-Control": "private, max-age=60"},
    )
