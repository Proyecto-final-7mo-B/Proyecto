"""Cálculo de GET /progreso (contrato v1.9, §6.7). Funciones puras: sin base de datos.

Reglas que decidimos (el contrato no las detalla):
- Solo cuentan los hábitos activos y desde el día en que se crearon.
- Un hábito "N por semana" no tiene días fijos: en el calendario cuenta como programado solo los
  días que tiene registro (la misma regla que las rachas). Para el porcentaje se esperan
  N × días / 7 sesiones.
- Los días después de `fecha` (el "hoy" del usuario) salen en por_dia, pero con cumplimiento null:
  todavía se pueden hacer. Los porcentajes del periodo se calculan solo hasta `fecha`.
- Los porcentajes se topan en 100 y se redondean a 2 decimales.
"""

from calendar import monthrange
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, timedelta
from typing import Any
from uuid import UUID

from kaizen.dominio.reglas.frecuencia import NPorSemana, frecuencia_de
from kaizen.dominio.reglas.rachas import lunes_de


@dataclass(frozen=True, slots=True)
class HabitoProgreso:
    """Lo que el cálculo de progreso necesita de cada hábito activo."""

    id: UUID
    nombre: str
    categoria: str
    categoria_clave: str
    subcategoria_clave: str
    frecuencia_tipo: str
    dias_semana: int | None
    veces_semana: int | None
    creado: date  # día local en que se creó
    meta: float
    meta_inicial: float  # la del nivel 1
    racha_maxima: int
    factor_a_base: float | None  # para convertir a minutos (OMS); None si no se puede


@dataclass(frozen=True, slots=True)
class RegistroProgreso:
    habito_id: UUID
    fecha: date
    cumplido: bool
    valor: float | None


@dataclass(frozen=True, slots=True)
class ReferenciaOms:
    """Rango de actividad moderada de la OMS (de referencia_cientifica, aerobico_moderado)."""

    desde: float
    hasta: float
    cita: str


@dataclass(frozen=True, slots=True)
class DatosProgreso:
    habitos: list[HabitoProgreso]
    registros: list[RegistroProgreso]
    oms: ReferenciaOms | None


PERIODOS = ("semana", "mes", "anio")
AEROBICOS = {"aerobico_moderado": 1, "vigoroso": 2}  # OMS: 1 min vigoroso = 2 moderados


def rango(periodo: str, fecha: date) -> tuple[date, date]:
    """Primer y último día del periodo que contiene a `fecha` (la semana va de lunes a domingo)."""
    if periodo == "semana":
        lunes = lunes_de(fecha)
        return lunes, lunes + timedelta(days=6)
    if periodo == "mes":
        return fecha.replace(day=1), fecha.replace(day=monthrange(fecha.year, fecha.month)[1])
    return date(fecha.year, 1, 1), date(fecha.year, 12, 31)


def anterior(periodo: str, desde: date) -> tuple[date, date]:
    """El periodo anterior completo (la semana, el mes o el año de antes)."""
    return rango(periodo, desde - timedelta(days=1))


def _dias(desde: date, hasta: date) -> list[date]:
    return [desde + timedelta(days=i) for i in range((hasta - desde).days + 1)]


def _porcentaje(cumplidos: float, esperados: float) -> float | None:
    if esperados <= 0:
        return None
    return round(min(100.0, 100.0 * cumplidos / esperados), 2)


class _Indice:
    """Los registros por (hábito, día), para no recorrer la lista en cada consulta."""

    def __init__(self, registros: list[RegistroProgreso]) -> None:
        self._por_clave = {(r.habito_id, r.fecha): r for r in registros}

    def de(self, habito_id: UUID, dia: date) -> RegistroProgreso | None:
        return self._por_clave.get((habito_id, dia))


def _programado(h: HabitoProgreso, dia: date, indice: _Indice) -> bool:
    if dia < h.creado:
        return False
    frecuencia = frecuencia_de(h.frecuencia_tipo, h.dias_semana, h.veces_semana)
    if isinstance(frecuencia, NPorSemana):
        return indice.de(h.id, dia) is not None
    return frecuencia.es_programado(dia)


def _cumplimiento_habito(
    h: HabitoProgreso, desde: date, corte: date, indice: _Indice
) -> tuple[float, float]:
    """(cumplidos, esperados) de un hábito entre `desde` y `corte`."""
    inicio = max(desde, h.creado)
    if inicio > corte:
        return 0.0, 0.0
    dias = _dias(inicio, corte)
    if h.frecuencia_tipo == "n_por_semana" and h.veces_semana:
        esperados = h.veces_semana * len(dias) / 7
        cumplidos = sum(1 for d in dias if (r := indice.de(h.id, d)) is not None and r.cumplido)
    else:
        programados = [d for d in dias if _programado(h, d, indice)]
        esperados = len(programados)
        cumplidos = sum(1 for d in programados if (r := indice.de(h.id, d)) and r.cumplido)
    return float(cumplidos), float(esperados)


def _global(
    habitos: list[HabitoProgreso], desde: date, corte: date, indice: _Indice
) -> float | None:
    totales = [_cumplimiento_habito(h, desde, corte, indice) for h in habitos]
    return _porcentaje(sum(c for c, _ in totales), sum(e for _, e in totales))


def _actividad_semanal(datos: DatosProgreso, fecha: date) -> dict[str, Any] | None:
    aerobicos = [h for h in datos.habitos if h.subcategoria_clave in AEROBICOS and h.factor_a_base]
    if not aerobicos:
        return None
    lunes = lunes_de(fecha)
    domingo = lunes + timedelta(days=6)
    minutos: dict[str, float] = defaultdict(float)
    por_id = {h.id: h for h in aerobicos}
    for r in datos.registros:
        h = por_id.get(r.habito_id)
        if h and r.cumplido and lunes <= r.fecha <= domingo:
            minutos[h.subcategoria_clave] += (r.valor if r.valor is not None else h.meta) * (
                h.factor_a_base or 0
            )
    moderados = round(minutos["aerobico_moderado"], 2)
    vigorosos = round(minutos["vigoroso"], 2)
    anio, semana, _ = fecha.isocalendar()
    return {
        "semana": f"{anio}-W{semana:02d}",
        "minutos_moderados": moderados,
        "minutos_vigorosos": vigorosos,
        "equivalente_moderado": round(moderados + AEROBICOS["vigoroso"] * vigorosos, 2),
        "recomendado_desde": datos.oms.desde if datos.oms else 150.0,
        "recomendado_hasta": datos.oms.hasta if datos.oms else 300.0,
        "cita": datos.oms.cita if datos.oms else "OMS 2020: 150–300 min/semana",
    }


def calcular(periodo: str, fecha: date, datos: DatosProgreso) -> dict[str, Any]:
    """Arma la respuesta de GET /progreso. `datos` trae los registros desde el periodo anterior."""
    desde, hasta = rango(periodo, fecha)
    corte = min(hasta, fecha)
    indice = _Indice(datos.registros)
    habitos = datos.habitos

    por_dia = []
    for dia in _dias(desde, hasta):
        programados = [h for h in habitos if _programado(h, dia, indice)]
        cumplidos = sum(1 for h in programados if (r := indice.de(h.id, dia)) and r.cumplido)
        por_dia.append(
            {
                "fecha": dia,
                "programados": len(programados),
                "cumplidos": cumplidos,
                "cumplimiento": _porcentaje(cumplidos, len(programados)) if dia <= corte else None,
            }
        )

    por_habito = []
    for h in sorted(habitos, key=lambda x: x.nombre):
        c, e = _cumplimiento_habito(h, desde, corte, indice)
        por_habito.append(
            {"habito_id": h.id, "nombre": h.nombre, "cumplimiento": _porcentaje(c, e)}
        )

    actual = _global(habitos, desde, corte, indice)
    previo_desde, previo_hasta = anterior(periodo, desde)
    previo = _global(habitos, previo_desde, previo_hasta, indice)

    mejores: dict[str, dict[str, Any]] = {}
    for h in habitos:
        actual_cat = mejores.get(h.categoria_clave)
        if actual_cat is None or h.racha_maxima > actual_cat["racha_maxima"]:
            mejores[h.categoria_clave] = {
                "categoria": h.categoria,
                "categoria_clave": h.categoria_clave,
                "racha_maxima": h.racha_maxima,
            }
    crecimientos = [
        100.0 * (h.meta - h.meta_inicial) / h.meta_inicial for h in habitos if h.meta_inicial > 0
    ]

    return {
        "periodo": periodo,
        "desde": desde,
        "hasta": hasta,
        "cumplimiento": actual,
        "variacion": round(actual - previo, 2)
        if actual is not None and previo is not None
        else None,
        "habitos_activos": len(habitos),
        "por_dia": por_dia,
        "por_habito": por_habito,
        "mejores_rachas": sorted(
            mejores.values(), key=lambda m: (-m["racha_maxima"], m["categoria"])
        ),
        "crecimiento_metas": round(sum(crecimientos) / len(crecimientos), 2)
        if crecimientos
        else None,
        "actividad_semanal": _actividad_semanal(datos, fecha),
    }
