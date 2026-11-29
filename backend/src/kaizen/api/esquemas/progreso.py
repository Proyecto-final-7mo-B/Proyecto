"""Esquema de la respuesta de GET /progreso (contrato v1.9, §6.7)."""

from datetime import date
from typing import Literal
from uuid import UUID

from pydantic import BaseModel

Periodo = Literal["semana", "mes", "anio"]


class Dia(BaseModel):
    fecha: date
    programados: int
    cumplidos: int
    cumplimiento: float | None  # null en los días que todavía no llegan


class CumplimientoHabito(BaseModel):
    habito_id: UUID
    nombre: str
    cumplimiento: float | None


class MejorRacha(BaseModel):
    categoria: str
    categoria_clave: str
    racha_maxima: int


class ActividadSemanal(BaseModel):
    semana: str
    minutos_moderados: float
    minutos_vigorosos: float
    equivalente_moderado: float
    recomendado_desde: float
    recomendado_hasta: float
    cita: str


class Progreso(BaseModel):
    periodo: Periodo
    desde: date
    hasta: date
    cumplimiento: float | None
    variacion: float | None
    habitos_activos: int
    por_dia: list[Dia]
    por_habito: list[CumplimientoHabito]
    mejores_rachas: list[MejorRacha]
    crecimiento_metas: float | None
    actividad_semanal: ActividadSemanal | None
