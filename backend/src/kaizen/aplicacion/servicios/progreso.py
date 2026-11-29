"""Caso de uso de GET /progreso (contrato v1.9, §6.7).

El servicio decide el "hoy" del usuario y qué días pedir a la base; el cálculo es una función
pura del dominio (dominio/reglas/progreso.py), fácil de probar sin base de datos.
"""

from collections.abc import Callable
from datetime import UTC, date, datetime, timedelta
from zoneinfo import ZoneInfo

from kaizen.aplicacion.puertos import Objeto, RepositorioProgreso, UsuarioActual
from kaizen.aplicacion.servicios.habitos import validar_fecha_hoy
from kaizen.dominio.reglas import progreso
from kaizen.dominio.reglas.rachas import lunes_de


class ServicioProgreso:
    def __init__(
        self, repo: RepositorioProgreso, reloj: Callable[[], datetime] = lambda: datetime.now(UTC)
    ) -> None:
        self._repo = repo
        self._reloj = reloj

    def progreso(
        self, usuario: UsuarioActual, zona: str, periodo: str, fecha: date | None
    ) -> Objeto:
        hoy = self._reloj().astimezone(ZoneInfo(zona)).date()
        dia = validar_fecha_hoy(fecha, hoy)
        desde, hasta = progreso.rango(periodo, dia)
        previo_desde, _ = progreso.anterior(periodo, desde)
        # registros desde el periodo anterior (para la variación) hasta el domingo de la semana
        # de `dia` (para la actividad semanal), que puede caer en el mes o el año siguiente
        fin = max(hasta, lunes_de(dia) + timedelta(days=6))
        datos = self._repo.datos(usuario, zona, previo_desde, fin)
        return progreso.calcular(periodo, dia, datos)
