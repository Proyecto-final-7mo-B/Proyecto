"""Esquemas de la Escalera Kaizen (contrato v1.9, §5 y §6.6)."""

from datetime import date, datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict

from kaizen.api.esquemas.habitos import Evaluacion

Tipo = Literal["subir", "bajar"]
Motivo = Literal["cumplimiento_alto", "cumplimiento_bajo", "excede_maximo", "cumplimiento"]
Estado = Literal["pendiente", "aceptada", "rechazada", "expirada"]


class Sugerencia(BaseModel):
    id: UUID
    habito_id: UUID
    habito_nombre: str
    tipo: Tipo
    motivo: Motivo
    meta_actual: float
    meta_propuesta: float
    cumplimiento_14d: float | None  # null cuando el motivo es excede_maximo
    cita: str | None
    estado: Estado
    creada_en: datetime
    resuelta_en: datetime | None


class SolicitudRespuesta(BaseModel):
    """ "Mantener" en la app = {"aceptar": false}."""

    model_config = ConfigDict(extra="forbid")

    aceptar: bool


class RespuestaSugerencia(BaseModel):
    estado: Literal["aceptada", "rechazada"]
    nivel: int | None
    meta_nueva: float | None


class Nivel(BaseModel):
    nivel: int
    meta: float
    desde: date
    hasta: date | None


class SugerenciaPendiente(BaseModel):
    id: UUID
    tipo: Tipo
    motivo: Motivo
    meta_propuesta: float
    cumplimiento_14d: float | None


class Cambio(BaseModel):
    fecha: date | None
    tipo: Tipo
    motivo: Motivo
    de: float
    a: float
    estado: Estado


class EscaleraHabito(BaseModel):
    habito_id: UUID
    escalera_activa: bool
    nivel_actual: int | None
    meta_actual: float
    unidad: str
    niveles: list[Nivel]
    sugerencia_pendiente: SugerenciaPendiente | None
    evaluacion: Evaluacion | None
    historial: list[Cambio]
