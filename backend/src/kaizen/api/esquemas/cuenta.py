"""Esquemas de la cuenta del usuario (contrato v1.9, §6.2)."""

from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, StrictBool, field_validator

from kaizen.dominio.reglas.contrasena import MAXIMO


class Estricto(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Cuenta(BaseModel):
    id: UUID
    nombre: str
    email: str
    pais: str
    region: str
    rol: str
    fecha_registro: datetime
    consentimiento_senales: bool
    consentimiento_senales_en: datetime | None


class SolicitudNombre(Estricto):
    """Solo el nombre: el correo y el país no se cambian desde la app."""

    nombre: str = Field(min_length=1, max_length=80)

    @field_validator("nombre")
    @classmethod
    def _sin_espacios_de_mas(cls, nombre: str) -> str:
        if not nombre.strip():
            raise ValueError("El nombre no puede estar vacío")
        return nombre.strip()


class SolicitudContrasena(Estricto):
    actual: str = Field(min_length=1, max_length=MAXIMO)
    nueva: str = Field(min_length=1, max_length=MAXIMO)  # la política se revisa en el servicio


class SolicitudConsentimientos(Estricto):
    senales: StrictBool  # "no" o 0 no cuentan: retirar el consentimiento borra datos


class Consentimientos(BaseModel):
    senales: bool
    senales_borradas: int


class SolicitudEliminar(Estricto):
    contrasena: str = Field(min_length=1, max_length=MAXIMO)
