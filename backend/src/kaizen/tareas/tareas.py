"""Cada tarea es una función que recibe la conexión y la fecha (UTC) y regresa lo que hizo."""

from collections.abc import Callable
from dataclasses import dataclass, field
from datetime import date
from typing import Any, Protocol


class Conexion(Protocol):
    """Lo que usan las tareas de una conexión de psycopg."""

    def execute(self, query: Any, params: Any = ...) -> Any: ...


@dataclass(frozen=True)
class Resultado:
    tarea: str
    datos: dict[str, Any] = field(default_factory=dict)
    ok: bool = True
    aviso: str | None = None


def _uno(conn: Conexion, sql: str, params: tuple[Any, ...] = ()) -> tuple[Any, ...]:
    fila = conn.execute(sql, params).fetchone()
    return tuple(fila) if fila else ()


def escalera(conn: Conexion, hoy: date) -> Resultado:
    (creadas,) = _uno(conn, "CALL sp_generar_sugerencias(NULL, %s, NULL)", (hoy,))
    return Resultado("escalera", {"sugerencias_creadas": int(creadas or 0)})


def limpieza(conn: Conexion, hoy: date) -> Resultado:
    sesiones, tokens = _uno(conn, "CALL sp_limpiar_expirados(NULL, NULL)")
    return Resultado(
        "limpieza", {"sesiones_borradas": int(sesiones or 0), "tokens_borrados": int(tokens or 0)}
    )


def logros(conn: Conexion, hoy: date) -> Resultado:
    (otorgados,) = _uno(conn, "CALL sp_otorgar_logros_semanales(%s, NULL)", (hoy,))
    return Resultado("logros", {"logros_otorgados": int(otorgados or 0)})


def verificar_rachas(conn: Conexion, hoy: date) -> Resultado:
    """Reconstruye todas las rachas: si alguna estaba mal, un trigger falló y hay que revisarlo."""
    (corregidas,) = _uno(conn, "CALL sp_reconstruir_rachas(NULL, NULL)")
    n = int(corregidas or 0)
    if n:
        aviso = f"{n} rachas no coincidían con el historial: revisar los triggers de registro"
        return Resultado("verificar-rachas", {"rachas_corregidas": n}, ok=False, aviso=aviso)
    return Resultado("verificar-rachas", {"rachas_corregidas": 0})


def particiones(conn: Conexion, hoy: date) -> Resultado:
    """La bitácora tiene una partición por mes: deja creadas las de los 2 meses siguientes."""
    meses = []
    for adelante in (1, 2):
        anio, mes = divmod(hoy.month - 1 + adelante, 12)
        inicio = date(hoy.year + anio, mes + 1, 1)
        conn.execute("CALL sp_crear_particion_bitacora(%s)", (inicio,))
        meses.append(inicio.strftime("%Y-%m"))
    return Resultado("particiones", {"meses": meses})


TAREAS: dict[str, Callable[[Conexion, date], Resultado]] = {
    "escalera": escalera,
    "limpieza": limpieza,
    "logros": logros,
    "verificar-rachas": verificar_rachas,
    "particiones": particiones,
}
