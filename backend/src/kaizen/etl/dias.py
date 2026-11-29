"""Un renglón por hábito y día: la base del resumen diario, el Laboratorio y los indicadores.

La racha de cada día se calcula con la misma regla que `fn_rachas` y que `CalculadoraRacha`
(protector incluido): se cuenta desde el primer registro; un día programado sin cumplir la rompe,
salvo el primero de cada semana ISO si la racha va en más de 0 (ese día queda `protegido`). En "N
por semana" solo cuentan los días con registro.
"""

from bisect import bisect_right
from collections import defaultdict
from datetime import date, datetime, timedelta
from typing import Any

import pandas as pd

from kaizen.dominio.reglas.frecuencia import Diaria, DiasSemana, Frecuencia, NPorSemana
from kaizen.dominio.reglas.rachas import lunes_de

COLUMNAS = [
    "habito_id",
    "usuario_id",
    "region",
    "categoria_id",
    "subcategoria_id",
    "fecha",
    "programado",
    "cumplido",
    "protegido",
    "registro",
    "valor",
    "hora",
    "nivel",
    "racha",
    "cumplidos_acum",
    "dias_desde_creacion",
    "capsula_objetivo",
    "capsula_abierta",
]


def frecuencia_de(tipo: str, dias: Any, veces: Any) -> Frecuencia:
    """La frecuencia de dominio a partir de las columnas de `habito`."""
    if tipo == "dias_semana":
        return DiasSemana(int(dias))
    if tipo == "n_por_semana":
        return NPorSemana(int(veces))
    return Diaria()


def _hora(registrado_en: Any, origen: Any) -> int | None:
    """Hora UTC del check-in (los enviados sin conexión llevan la hora del envío: no cuentan)."""
    if origen == "offline" or not isinstance(registrado_en, datetime):
        return None
    return registrado_en.hour


def expandir(
    habitos: pd.DataFrame,
    registros: pd.DataFrame,
    niveles: pd.DataFrame,
    capsulas: pd.DataFrame,
    hoy: date,
) -> pd.DataFrame:
    """Días desde que se creó cada hábito activo hasta `hoy` (incluido)."""
    por_habito: dict[str, dict[date, tuple[bool, float | None, int | None]]] = defaultdict(dict)
    for r in registros.itertuples(index=False):
        valor = None if pd.isna(r.valor) else float(r.valor)
        por_habito[r.habito_id][r.fecha] = (
            bool(r.cumplido),
            valor,
            _hora(r.registrado_en, r.origen),
        )

    niveles_de: dict[str, tuple[list[date], list[int]]] = {}
    for hid, grupo in niveles.sort_values("vigente_desde").groupby("habito_id"):
        niveles_de[str(hid)] = (list(grupo["vigente_desde"]), [int(n) for n in grupo["nivel"]])

    capsulas_de: dict[str, list[tuple[date, int, date | None]]] = defaultdict(list)
    for c in capsulas.sort_values("creada").itertuples(index=False):
        abierta = None if pd.isna(c.abierta) else c.abierta
        capsulas_de[c.habito_id].append((c.creada, int(c.racha_objetivo), abierta))

    filas: list[tuple[Any, ...]] = []
    for h in habitos[habitos["activo"]].itertuples(index=False):
        frecuencia = frecuencia_de(h.frecuencia_tipo, h.dias_semana, h.veces_semana)
        historial = por_habito.get(h.habito_id, {})
        primero = min(historial) if historial else None
        fechas_nivel, numeros_nivel = niveles_de.get(h.habito_id, ([], []))
        caps = capsulas_de.get(h.habito_id, [])
        actual = acumulados = 0
        semana_protegida: date | None = None
        dia = h.creado
        while dia <= hoy:
            reg = historial.get(dia)
            if frecuencia.es_programado(dia):
                programado, cumplido = True, bool(reg and reg[0])
            elif not frecuencia.rompe_si_falta() and reg is not None:
                programado, cumplido = True, reg[0]
            else:
                programado, cumplido = False, False
            protegido = False
            if programado and primero is not None and dia >= primero:
                if cumplido:
                    actual += 1
                elif actual > 0 and semana_protegida != lunes_de(dia):
                    semana_protegida = lunes_de(dia)
                    protegido = True
                else:
                    actual = 0
            if cumplido:
                acumulados += 1
            i = bisect_right(fechas_nivel, dia)
            nivel = numeros_nivel[i - 1] if i else 1
            objetivo: int | None = None
            abierta = False
            for creada, meta, abierta_en in caps:
                if creada <= dia:
                    objetivo, abierta = meta, abierta_en is not None and abierta_en <= dia
            filas.append(
                (
                    h.habito_id,
                    h.usuario_id,
                    h.region,
                    h.categoria_id,
                    h.subcategoria_id,
                    dia,
                    programado,
                    cumplido,
                    protegido,
                    reg is not None,
                    reg[1] if reg else None,
                    reg[2] if reg else None,
                    nivel,
                    actual,
                    acumulados,
                    (dia - h.creado).days,
                    objetivo,
                    abierta,
                )
            )
            dia += timedelta(days=1)
    return pd.DataFrame(filas, columns=COLUMNAS)
