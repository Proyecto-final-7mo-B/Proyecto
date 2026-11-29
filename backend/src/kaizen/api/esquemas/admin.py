"""Esquemas del panel de administración: usuarios y métricas (contrato v1.9, §6.10)."""

from datetime import datetime
from typing import Literal, Self
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator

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

    suspendido: bool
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
