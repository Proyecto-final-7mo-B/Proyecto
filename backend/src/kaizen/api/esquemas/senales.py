"""Esquemas de las señales de ánimo y energía (contrato v1.9, §6.8)."""

from datetime import date
from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field, StrictInt

Escala = Annotated[StrictInt, Field(ge=1, le=5)]  # 1 = muy bajo · 5 = muy alto


class SolicitudSenal(BaseModel):
    model_config = ConfigDict(extra="forbid")

    fecha: date  # día local del usuario
    animo: Escala
    energia: Escala


class Senal(BaseModel):
    fecha: date
    animo: int
    energia: int
