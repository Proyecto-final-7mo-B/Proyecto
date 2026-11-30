"""Esquemas del panel de administración: usuarios y métricas (contrato v1.9, §6.10)."""

from datetime import datetime
from typing import Annotated, Literal, Self
from uuid import UUID

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    StrictBool,
    StringConstraints,
    model_validator,
)

from kaizen.api.esquemas.habitos import Sentido, Subcategoria

Region = Literal["MX-NORTE", "MX-CENTRO-SUR", "LATAM"]
Rol = Literal["usuario", "admin"]


class UsuarioAdmin(BaseModel):
    """Lo que ve el admin de un usuario: nombre y correo enmascarados (v_usuario_admin)."""

    id: UUID
    region: Region
    pais: str
    rol: Rol
    fecha_registro: datetime
    nombre_mascara: str
    email_mascara: str
    bloqueado: bool
    consiente_senales: bool
    suspendido: bool
    suspendido_en: datetime | None
    suspension_motivo: str | None


class PaginaUsuarios(BaseModel):
    elementos: list[UsuarioAdmin]
    pagina: int
    por_pagina: int
    total: int


class SolicitudSuspension(BaseModel):
    """{"suspendido": true, "motivo": "…"} o {"suspendido": false}."""

    model_config = ConfigDict(extra="forbid")

    suspendido: StrictBool  # "sí" o 1 no cuentan: suspender cierra sus sesiones
    motivo: str | None = Field(default=None, min_length=3, max_length=200)

    @model_validator(mode="after")
    def _motivo_al_suspender(self) -> Self:
        if self.suspendido and (self.motivo is None or len(self.motivo.strip()) < 3):
            raise ValueError("Para suspender se necesita un motivo (3 a 200 caracteres)")
        if not self.suspendido:
            self.motivo = None  # al reactivar el motivo se borra
        return self


class ResumenMetricas(BaseModel):
    usuarios_activos: int | None  # null si la analítica no responde
    variacion: float | None
    cumplimiento_global: float | None
    categorias_activas: int


class MetricaRegion(BaseModel):
    region: Region
    categoria: str
    usuarios: int
    habitos: int
    racha_promedio: float | None


class Metricas(BaseModel):
    resumen: ResumenMetricas
    por_region: list[MetricaRegion]


# ---------------------------------------------------------------- catálogo

Nombre = Annotated[str, StringConstraints(strip_whitespace=True, min_length=2, max_length=40)]
UnidadNueva = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=20)]


class Estricto(BaseModel):
    model_config = ConfigDict(extra="forbid")


class SolicitudCategoria(Estricto):
    nombre: Nombre


class CambioCatalogo(Estricto):
    """PATCH de categoría o subcategoría: el nombre, activa, o los dos."""

    nombre: Nombre | None = None
    activa: StrictBool | None = None

    @model_validator(mode="after")
    def _algo_que_cambiar(self) -> Self:
        if self.nombre is None and self.activa is None:
            raise ValueError("Manda nombre, activa o los dos")
        return self


class SolicitudSubcategoria(Estricto):
    nombre: Nombre
    sentido: Sentido
    unidades: list[UnidadNueva] = Field(min_length=1, max_length=10)

    @model_validator(mode="after")
    def _sin_repetidas(self) -> Self:
        if len({u.lower() for u in self.unidades}) != len(self.unidades):
            raise ValueError("Las unidades no se pueden repetir")
        return self


class SolicitudReferencia(Estricto):
    """El rango científico, en la unidad base y el periodo de la referencia."""

    periodo: Literal["dia", "semana"]
    unidad_base: str = Field(min_length=1, max_length=20)
    optimo_desde: float = Field(ge=0)
    optimo_hasta: float = Field(ge=0)
    maximo: float | None = Field(default=None, ge=0)
    piso_bajada: float | None = Field(default=None, ge=0)
    cita: str = Field(min_length=3, max_length=120)
    fuentes: str = Field(pattern=r"^F[0-9]{2}(, F[0-9]{2})*$", examples=["F11, F12"])
    url: str = Field(pattern=r"^https://", max_length=500)
    confianza: Literal["alta", "media", "baja"]
    nota: str | None = Field(default=None, max_length=300)

    @model_validator(mode="after")
    def _rangos(self) -> Self:
        if self.optimo_hasta < self.optimo_desde:
            raise ValueError("optimo_hasta no puede ser menor que optimo_desde")
        if self.maximo is not None and self.maximo < self.optimo_hasta:
            raise ValueError("maximo no puede ser menor que optimo_hasta")
        if self.piso_bajada is not None and self.piso_bajada > self.optimo_hasta:
            raise ValueError("piso_bajada no puede pasar de optimo_hasta")
        return self


class CategoriaAdmin(BaseModel):
    id: UUID
    nombre: str
    activa: bool


class SubcategoriaAdmin(Subcategoria):
    activa: bool


class CategoriaArbolAdmin(BaseModel):
    id: UUID
    clave: str
    nombre: str
    color: str
    icono: str
    activa: bool
    subcategorias: list[SubcategoriaAdmin]
