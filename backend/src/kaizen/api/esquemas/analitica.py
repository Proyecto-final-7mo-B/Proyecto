"""Esquemas de la analítica (contrato v1.8): Laboratorio (§6.8) y panel de admin (§6.10)."""

from typing import Annotated, Any
from uuid import UUID

from fastapi import Query
from pydantic import BaseModel, ConfigDict

from kaizen.dominio.reglas.laboratorio import SEMANA_ISO

# Solo texto con la forma "2026-W47": un {"$gt": ""} o cualquier otra cosa da 422 aquí mismo
Semana = Annotated[str | None, Query(pattern=SEMANA_ISO, examples=["2026-W47"])]


class HabitoRelacionado(BaseModel):
    id: UUID
    nombre: str


class Perspectiva(BaseModel):
    """Los campos de cada tipo vienen del ETL (ver la tabla del contrato); se pasan tal cual."""

    model_config = ConfigDict(extra="allow")

    tipo: str
    categoria: str | None = None
    habitos: list[HabitoRelacionado]
    texto: str


class Perspectivas(BaseModel):
    semana: str
    datos_suficientes: bool
    generado_en: str | None  # ISO 8601 con Z
    perspectivas: list[Perspectiva]


class PanelAnalitica(BaseModel):
    """El documento panel_admin del ETL: resumen, indicadores I1-I8 y estado del ETL."""

    model_config = ConfigDict(extra="allow")

    generado_en: str
    proxima_corrida: str | None = None
    datos_sinteticos: bool | None = None
    resumen: dict[str, Any]
    indicadores: list[dict[str, Any]]
    etl: dict[str, Any] | None = None
