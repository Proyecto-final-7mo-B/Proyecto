"""Casos de uso de las señales diarias de ánimo y energía (F2, contrato v1.9, §6.8).

Las señales alimentan el Laboratorio (el ETL busca asociaciones entre hábitos y ánimo). Pueden
ser datos sensibles (salud), por eso la base solo las guarda si el usuario dio su
consentimiento (trigger T8, KZ008 -> 403 consentimiento-requerido). Aquí van las reglas de la
API: no se registran días futuros y una consulta abarca 366 días como máximo.
"""

from collections.abc import Callable
from datetime import UTC, date, datetime
from zoneinfo import ZoneInfo

from kaizen.aplicacion.puertos import Objeto, RepositorioSenales, UsuarioActual
from kaizen.dominio.excepciones import FechaFueraDeRango, ValidacionError

MAXIMO_DIAS = 366


class ServicioSenales:
    def __init__(
        self, repo: RepositorioSenales, reloj: Callable[[], datetime] = lambda: datetime.now(UTC)
    ) -> None:
        self._repo = repo
        self._reloj = reloj

    def guardar(
        self, usuario: UsuarioActual, zona: str, fecha: date, animo: int, energia: int
    ) -> Objeto:
        """Guarda la señal del día; si ya había una ese día, la reemplaza."""
        hoy = self._reloj().astimezone(ZoneInfo(zona)).date()
        if fecha > hoy:
            raise FechaFueraDeRango("No se puede registrar un día que todavía no llega")
        return self._repo.guardar(usuario, zona, fecha, animo, energia)

    def consultar(
        self, usuario: UsuarioActual, zona: str, desde: date, hasta: date
    ) -> list[Objeto]:
        """Las señales entre `desde` y `hasta` (incluidos), de la más antigua a la más nueva."""
        if desde > hasta:
            raise ValidacionError("desde no puede ser después de hasta", campo="desde")
        if (hasta - desde).days + 1 > MAXIMO_DIAS:
            raise ValidacionError(f"El rango es de {MAXIMO_DIAS} días como máximo", campo="hasta")
        return self._repo.consultar(usuario, zona, desde, hasta)
