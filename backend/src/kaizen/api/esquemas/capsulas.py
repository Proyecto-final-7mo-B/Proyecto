"""Esquemas de las cápsulas del tiempo (contrato v1.9, §5 y §6.9)."""

from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator

from kaizen.infraestructura.seguridad.cifrado import MAX_MENSAJE

Estado = Literal["sellada", "abierta"]


class SolicitudCapsula(BaseModel):
    model_config = ConfigDict(extra="forbid")

    habito_id: UUID
    mensaje: str = Field(min_length=1)
    racha_objetivo: Literal[7, 30, 66]
    tiene_foto: bool = False  # la foto nunca se sube: vive en el teléfono

    @field_validator("mensaje")
    @classmethod
    def _bytes(cls, mensaje: str) -> str:
        if len(mensaje.encode("utf-8")) > MAX_MENSAJE:  # un emoji ocupa 4 bytes
            raise ValueError(f"Máximo {MAX_MENSAJE} bytes")
        return mensaje


class Capsula(BaseModel):
    """Nunca lleva el mensaje: solo se ve al abrirla."""

    id: UUID
    habito_id: UUID
    habito_nombre: str
    racha_objetivo: int
    progreso: int  # racha máxima desde que se selló
    se_puede_abrir: bool
    estado: Estado
    tiene_foto: bool
    creada_en: datetime
    abierta_en: datetime | None


class CapsulaAbierta(BaseModel):
    id: UUID
    mensaje: str
    abierta_en: datetime
