"""Esquemas de /auth (contrato v1.9, §5 y §6.1)."""

from typing import Annotated, Any, Literal, Self
from uuid import UUID

from pydantic import (
    BaseModel,
    BeforeValidator,
    ConfigDict,
    Field,
    field_validator,
    model_validator,
)

from kaizen.dominio.reglas.contrasena import MAXIMO

PATRON_CORREO = r"^[^@\s]+@[^@\s]+\.[^@\s]+$"  # el mismo CHECK que usuario.email


def _normalizar(valor: Any) -> Any:
    """Contrato §4: el correo se normaliza sin espacios y en minúsculas antes de validarlo."""
    return valor.strip().lower() if isinstance(valor, str) else valor


Correo = Annotated[
    str,
    BeforeValidator(_normalizar),
    Field(max_length=254, pattern=PATRON_CORREO, examples=["demo@kaizen.test"]),
]


class Estricto(BaseModel):
    model_config = ConfigDict(extra="forbid")


class SolicitudLogin(Estricto):
    model_config = ConfigDict(
        extra="forbid",
        json_schema_extra={"examples": [{"email": "demo@kaizen.test", "contrasena": "…"}]},
    )

    email: Correo
    contrasena: str = Field(min_length=1, max_length=128)


class SolicitudRegistro(Estricto):
    """Cuerpo de /auth/registro. La política completa de la contraseña la revisa el servicio."""

    model_config = ConfigDict(
        extra="forbid",
        json_schema_extra={
            "examples": [
                {
                    "nombre": "Daniela",
                    "email": "dani@correo.com",
                    "contrasena": "…",
                    "pais": "MX",
                    "estado": "JAL",
                    "acepta_aviso": True,
                    "consiente_senales": False,
                }
            ]
        },
    )

    nombre: str = Field(min_length=1, max_length=80)
    email: Correo
    contrasena: str = Field(min_length=1, max_length=MAXIMO)
    pais: str = Field(pattern=r"^[A-Z]{2}$", examples=["MX"])
    estado: str | None = Field(default=None, pattern=r"^[A-Z]{3}$", examples=["JAL"])
    acepta_aviso: bool
    consiente_senales: bool = False

    @field_validator("nombre")
    @classmethod
    def _sin_espacios_de_mas(cls, nombre: str) -> str:
        if not nombre.strip():
            raise ValueError("El nombre no puede estar vacío")
        return nombre.strip()

    @field_validator("acepta_aviso")
    @classmethod
    def _acepta(cls, acepta: bool) -> bool:
        if not acepta:
            raise ValueError("Debes aceptar el aviso de privacidad")
        return acepta

    @model_validator(mode="after")
    def _estado_segun_pais(self) -> Self:
        """México lleva estado (para saber la región); los demás países, no."""
        if self.pais == "MX" and self.estado is None:
            raise ValueError("Para México el estado es obligatorio")
        if self.pais != "MX" and self.estado is not None:
            raise ValueError("Solo México lleva estado")
        return self


class SolicitudRecuperacion(Estricto):
    email: Correo


class SolicitudRestablecer(Estricto):
    token: str = Field(min_length=20, max_length=200)
    nueva: str = Field(min_length=1, max_length=MAXIMO)


class RespuestaRecuperacion(Estricto):
    detalle: str


class SolicitudRenovacion(Estricto):
    """Cuerpo de /auth/renovar y /auth/salir."""

    token_renovacion: str = Field(min_length=20, max_length=2048)


class UsuarioResumen(Estricto):
    id: UUID
    nombre: str
    rol: Literal["usuario", "admin"]
    region: str


class RespuestaTokens(Estricto):
    token_acceso: str
    token_renovacion: str
    tipo: Literal["Bearer"] = "Bearer"
    expira_en: int
    usuario: UsuarioResumen
