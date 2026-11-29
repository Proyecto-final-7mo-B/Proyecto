"""Etapa 6 · Laboratorio (F2): `perspectivas_semanales` de cada usuario con señales.

Se calcula sobre los 56 días que terminan el domingo de cada semana (o hoy, en la semana en curso).
Son asociaciones, no causas: el ETL solo guarda los números; el texto en español lo arma la API.

- `asociacion`: por categoría y variable, media de los días con la categoría cumplida menos la de
  los días sin cumplir. Se reporta con 7 días o más en cada grupo y una diferencia de 0.5 o más.
- `franja_horaria`: cumplimiento por franja con la hora local aproximada (MX: UTC−6; LATAM: UTC−5).
  Se reporta la mejor franja si tiene 7 check-ins o más y 10 puntos arriba de las demás.
- `riesgo_abandono`: cumplimiento de 7 días menor a 40 % y pendiente de 14 días negativa
  (numpy.polyfit).
- `capsula_cercana`: cápsula sellada a la que le faltan de 1 a 3 días de racha.
- `rango_evidencia`: volumen de la semana (o promedio diario) contra el óptimo de la referencia;
  solo semanas completas.
- `habito_formado`: el hábito llegó a 66 cumplimientos en esa semana (doc. 01 de la investigación).

Con menos de 14 días de señales hasta esa semana: `datos_suficientes: false` y sin perspectivas.
"""

from bisect import bisect_right
from collections.abc import Callable
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from typing import Any

import numpy as np
import pandas as pd

from kaizen.dominio.reglas.rachas import lunes_de

DIAS_VENTANA = 56
DIAS_MINIMOS = 14
MINIMO_GRUPO = 7
DELTA_MINIMO = 0.5
HABITO_FORMADO = 66
DESFASE_REGION = {"MX-NORTE": -6, "MX-CENTRO-SUR": -6, "LATAM": -5}


def semana_iso(dia: date) -> str:
    anio, numero, _ = dia.isocalendar()
    return f"{anio}-W{numero:02d}"


def franja(hora_local: int) -> str:
    if 5 <= hora_local <= 11:
        return "manana"
    if 12 <= hora_local <= 18:
        return "tarde"
    return "noche"


def zona(
    volumen: float, sentido: str, desde: float | None, hasta: float | None, maximo: float | None
) -> str:
    """La misma clasificación que `fn_zona_evidencia`: bajo, óptimo, alto o excesivo."""
    if hasta is None:
        return "sin_referencia"
    if maximo is not None and volumen > maximo:
        return "excesivo"
    if sentido == "reducir":
        return "optimo" if volumen <= hasta else "alto"
    if desde is not None and volumen < desde:
        return "bajo"
    return "optimo" if volumen <= hasta else "alto"


@dataclass(frozen=True)
class Asociacion:
    categoria: str
    variable: str
    delta: float
    dias_con: int
    dias_sin: int


def _ordinal(fechas: Any) -> np.ndarray[Any, Any]:
    return np.array([f.toordinal() for f in fechas], dtype=np.int64)


class DatosUsuario:
    """Los días de un usuario preparados una sola vez como arreglos de numpy.

    Cada semana solo recorta los arreglos: cuesta casi lo mismo calcular 2 semanas que 13.
    """

    def __init__(
        self, dias_u: pd.DataFrame, senales_u: dict[date, tuple[int, int]], desfase: int = -6
    ):
        prog = dias_u[dias_u["programado"]]
        prog = prog.assign(
            libre=~prog["protegido"], cumplido_libre=prog["cumplido"] & ~prog["protegido"]
        )
        por_dia = prog.groupby(["categoria", "fecha"], sort=True).agg(
            algun=("cumplido", "any"), n=("libre", "sum"), c=("cumplido_libre", "sum")
        )
        self.categorias: dict[str, dict[str, np.ndarray[Any, Any]]] = {}
        for categoria, g in por_dia.groupby(level=0):
            fechas = list(g.index.get_level_values(1))
            senal = [senales_u.get(f) for f in fechas]
            self.categorias[str(categoria)] = {
                "dia": _ordinal(fechas),
                "algun": g["algun"].to_numpy(dtype=bool),
                "n": g["n"].to_numpy(dtype=float),
                "c": g["c"].to_numpy(dtype=float),
                "animo": np.array([np.nan if x is None else x[0] for x in senal], dtype=float),
                "energia": np.array([np.nan if x is None else x[1] for x in senal], dtype=float),
            }
        con_hora = dias_u[dias_u["registro"] & dias_u["hora"].notna()]
        horas = (con_hora["hora"].astype(int).to_numpy() + desfase) % 24
        self.franjas = {
            "categoria": con_hora["categoria"].to_numpy(dtype=object),
            "dia": _ordinal(con_hora["fecha"]),
            "franja": np.array([franja(int(h)) for h in horas], dtype=object),
            "cumplido": con_hora["cumplido"].to_numpy(dtype=bool),
        }
        capsulas = dias_u[dias_u["capsula_objetivo"].notna() & ~dias_u["capsula_abierta"]]
        self.capsulas: dict[date, list[tuple[Any, ...]]] = {}
        for f in capsulas.itertuples(index=False):
            self.capsulas.setdefault(f.fecha, []).append(
                (f.categoria, f.subcategoria, int(f.capsula_objetivo), int(f.racha))
            )
        vol = dias_u[dias_u["volumen_base"].notna()]
        self.volumen = {
            "clave": vol["subcategoria_clave"].to_numpy(dtype=object),
            "categoria": vol["categoria"].to_numpy(dtype=object),
            "dia": _ordinal(vol["fecha"]),
            "valor": vol["volumen_base"].to_numpy(dtype=float),
        }
        formados = dias_u[dias_u["cumplidos_acum"] >= HABITO_FORMADO]
        primeros = formados.groupby("habito_id", sort=False).first()
        self.formados = [
            (f.fecha.toordinal(), f.categoria, f.subcategoria, f.subcategoria_clave)
            for f in primeros.itertuples()
        ]

    def asociaciones(self, desde: date, hasta: date) -> list[Asociacion]:
        lo, hi = desde.toordinal(), hasta.toordinal()
        resultado = []
        for categoria, a in self.categorias.items():
            m = (a["dia"] >= lo) & (a["dia"] <= hi) & ~np.isnan(a["energia"])
            con, sin = m & a["algun"], m & ~a["algun"]
            n_con, n_sin = int(con.sum()), int(sin.sum())
            if n_con < MINIMO_GRUPO or n_sin < MINIMO_GRUPO:
                continue
            for variable in ("energia", "animo"):
                delta = float(a[variable][con].mean() - a[variable][sin].mean())
                resultado.append(Asociacion(categoria, variable, delta, n_con, n_sin))
        return resultado


def asociaciones(
    dias_u: pd.DataFrame, senales_u: dict[date, tuple[int, int]], desde: date, hasta: date
) -> list[Asociacion]:
    """Por categoría con ≥ 7 días con y sin cumplir (y señal): diferencia de ánimo y energía."""
    return DatosUsuario(dias_u, senales_u).asociaciones(desde, hasta)


class AnalizadorLaboratorio:
    def __init__(self, referencias: pd.DataFrame, regiones: dict[str, str], hoy: date) -> None:
        self._refs = {r.subcategoria_clave: r for r in referencias.itertuples(index=False)}
        self._regiones = regiones
        self._hoy = hoy

    def semanas(self, cuantas: int) -> list[date]:
        """Los lunes de la semana en curso y de las `cuantas - 1` anteriores."""
        lunes = lunes_de(self._hoy)
        return [lunes - timedelta(weeks=i) for i in range(cuantas)]

    def documentos(
        self,
        dias: pd.DataFrame,
        senales: pd.DataFrame,
        sdn: Callable[[str], str],
        semanas: int,
        ahora: datetime,
    ) -> list[dict[str, Any]]:
        senales_de: dict[str, dict[date, tuple[int, int]]] = {}
        for s in senales.itertuples(index=False):
            senales_de.setdefault(s.usuario_id, {})[s.fecha] = (int(s.animo), int(s.energia))
        con_senal = dias[dias["usuario_id"].isin(senales_de.keys())]
        dias_de = {str(u): g for u, g in con_senal.groupby("usuario_id")}
        documentos = []
        for usuario_id, senales_u in senales_de.items():
            fechas_senal = sorted(senales_u)
            datos: DatosUsuario | None = None
            for lunes in self.semanas(semanas):
                domingo = min(lunes + timedelta(days=6), self._hoy)
                suficientes = bisect_right(fechas_senal, domingo) >= DIAS_MINIMOS
                perspectivas: list[dict[str, Any]] = []
                if suficientes:
                    if datos is None:
                        desfase = DESFASE_REGION.get(self._regiones.get(usuario_id, ""), -6)
                        datos = DatosUsuario(
                            dias_de.get(usuario_id, dias.iloc[0:0]), senales_u, desfase
                        )
                    perspectivas = self.perspectivas(datos, lunes, domingo)
                documentos.append(
                    {
                        "usuario_sdn": sdn(usuario_id),
                        "semana": semana_iso(lunes),
                        "datos_suficientes": suficientes,
                        "generado_en": ahora,
                        "perspectivas": perspectivas,
                    }
                )
        return documentos

    def perspectivas(self, datos: DatosUsuario, lunes: date, domingo: date) -> list[dict[str, Any]]:
        desde = domingo - timedelta(days=DIAS_VENTANA - 1)
        salida: list[dict[str, Any]] = [
            {
                "tipo": "asociacion",
                "categoria": a.categoria,
                "variable": a.variable,
                "delta": round(a.delta, 2),
                "dias_con": a.dias_con,
                "dias_sin": a.dias_sin,
            }
            for a in datos.asociaciones(desde, domingo)
            if abs(a.delta) >= DELTA_MINIMO
        ]
        salida += self._franjas(datos, desde, domingo)
        salida += self._riesgos(datos, domingo)
        salida += self._capsulas(datos, domingo)
        if domingo == lunes + timedelta(days=6) and domingo < self._hoy:
            salida += self._rangos(datos, lunes, domingo)
        salida += self._formados(datos, lunes, domingo)
        return salida

    @staticmethod
    def _franjas(datos: DatosUsuario, desde: date, domingo: date) -> list[dict[str, Any]]:
        f = datos.franjas
        m = (f["dia"] >= desde.toordinal()) & (f["dia"] <= domingo.toordinal())
        candidatos = []
        for categoria in sorted(set(f["categoria"][m])):
            mc = m & (f["categoria"] == categoria)
            tabla = {}
            for nombre in ("manana", "tarde", "noche"):
                mf = mc & (f["franja"] == nombre)
                if mf.sum() >= 3:
                    tabla[nombre] = (float(f["cumplido"][mf].mean()), int(mf.sum()))
            if len(tabla) < 2:
                continue
            mejor = max(tabla, key=lambda k: tabla[k][0])
            otras = max(v[0] for k, v in tabla.items() if k != mejor)
            if tabla[mejor][1] >= MINIMO_GRUPO and (tabla[mejor][0] - otras) * 100 >= 10:
                total = sum(v[1] for v in tabla.values())
                candidatos.append(
                    (total, {"tipo": "franja_horaria", "categoria": categoria, "franja": mejor})
                )
        candidatos.sort(key=lambda c: -c[0])
        return [c[1] for c in candidatos[:2]]

    @staticmethod
    def _riesgos(datos: DatosUsuario, domingo: date) -> list[dict[str, Any]]:
        hi = domingo.toordinal()
        salida = []
        for categoria, a in datos.categorias.items():
            m14 = (a["dia"] > hi - 14) & (a["dia"] <= hi)
            m7 = (a["dia"] > hi - 7) & (a["dia"] <= hi)
            n7 = a["n"][m7].sum()
            if n7 < 3:
                continue
            cumplimiento_7d = float(a["c"][m7].sum() / n7 * 100)
            dias_validos = m14 & (a["n"] > 0)
            if dias_validos.sum() < 5:
                continue
            x = (a["dia"][dias_validos] - hi).astype(float)
            y = a["c"][dias_validos] / a["n"][dias_validos] * 100
            pendiente = float(np.polyfit(x, y, 1)[0])
            if cumplimiento_7d < 40 and pendiente < 0:
                salida.append(
                    {
                        "tipo": "riesgo_abandono",
                        "categoria": categoria,
                        "cumplimiento_7d": round(cumplimiento_7d, 1),
                        "pendiente_14d": round(pendiente, 2),
                    }
                )
        return salida

    @staticmethod
    def _capsulas(datos: DatosUsuario, domingo: date) -> list[dict[str, Any]]:
        salida = []
        for categoria, subcategoria, objetivo, racha in datos.capsulas.get(domingo, []):
            falta = objetivo - racha
            if 1 <= falta <= 3:
                salida.append(
                    {
                        "tipo": "capsula_cercana",
                        "categoria": categoria,
                        "subcategoria": subcategoria,
                        "racha_objetivo": objetivo,
                        "dias_restantes": falta,
                    }
                )
        return salida

    def _rangos(self, datos: DatosUsuario, lunes: date, domingo: date) -> list[dict[str, Any]]:
        v = datos.volumen
        m = (v["dia"] >= lunes.toordinal()) & (v["dia"] <= domingo.toordinal())
        salida = []
        for clave in sorted(set(v["clave"][m])):
            ref = self._refs.get(str(clave))
            if ref is None or pd.isna(ref.optimo_hasta):
                continue
            mc = m & (v["clave"] == clave)
            por_dia: dict[int, float] = {}
            for d, valor in zip(v["dia"][mc], v["valor"][mc], strict=True):
                por_dia[int(d)] = por_dia.get(int(d), 0.0) + float(valor)
            if ref.periodo == "semana":
                if len(por_dia) < 2:
                    continue
                volumen = sum(por_dia.values())
            else:
                if len(por_dia) < 3:
                    continue
                volumen = sum(por_dia.values()) / len(por_dia)
            desde = None if pd.isna(ref.optimo_desde) else float(ref.optimo_desde)
            maximo = None if pd.isna(ref.maximo) else float(ref.maximo)
            salida.append(
                {
                    "tipo": "rango_evidencia",
                    "categoria": v["categoria"][mc][0],
                    "subcategoria": ref.subcategoria,
                    "subcategoria_clave": str(clave),
                    "zona": zona(volumen, str(ref.sentido), desde, float(ref.optimo_hasta), maximo),
                    "volumen": round(volumen, 1),
                    "unidad_base": ref.unidad_base,
                    "periodo": ref.periodo,
                    "optimo_desde": desde,
                    "optimo_hasta": float(ref.optimo_hasta),
                    "maximo": maximo,
                    "cita": ref.cita,
                }
            )
        return salida

    @staticmethod
    def _formados(datos: DatosUsuario, lunes: date, domingo: date) -> list[dict[str, Any]]:
        return [
            {
                "tipo": "habito_formado",
                "categoria": categoria,
                "subcategoria": subcategoria,
                "subcategoria_clave": clave,
                "dias": HABITO_FORMADO,
            }
            for dia, categoria, subcategoria, clave in datos.formados
            if lunes.toordinal() <= dia <= domingo.toordinal()
        ]
