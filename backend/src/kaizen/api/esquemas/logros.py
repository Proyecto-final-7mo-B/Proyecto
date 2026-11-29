"""Esquemas de los logros (contrato v1.9, §6.13)."""

from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel


class HabitoDelLogro(BaseModel):
    id: UUID
    nombre: str


class Logro(BaseModel):
    clave: str
    nombre: str
    descripcion: str
    icono: str  # nombre del ícono de Material Symbols
    tipo: Literal["racha", "evento", "semanal"]
    objetivo: int
    progreso: int  # de 0 a objetivo
    obtenido: bool
    obtenido_en: datetime | None
    habito: HabitoDelLogro | None  # con el que se obtuvo
    porque: str | None
    fuentes: str | None  # claves F## de GET /fuentes
