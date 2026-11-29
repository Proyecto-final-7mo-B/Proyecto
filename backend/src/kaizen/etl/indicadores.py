"""Etapa 7 · Indicadores I1–I8 y el resumen del panel de administración.

Un solo cálculo, dos salidas: el JSON que entrega `GET /admin/analitica` (la app dibuja las
gráficas) y las PNG de Matplotlib para el reporte técnico (`kaizen.reportes`). Todo grupo con menos
de 5 usuarios se omite (k-anonimato).

- I1 · ¿Cuánto cumplen los usuarios, día a día? Líneas (diario y promedio de 7 días).
- I2 · ¿Qué tan largas son las rachas en cada categoría? Boxplot.
- I3 · ¿Cuántos usuarios activos hay por región (fragmento)? Barras.
- I4 · ¿Funciona la Escalera? Cumplimiento 14 días antes y después de aceptar un ajuste. Barras
  agrupadas.
- I5 · ¿Qué categorías acompañan días con más ánimo o energía? Mapa de calor.
- I6 · ¿Las cápsulas ayudan a no abandonar? Hábitos activos a 30, 60 y 90 días. Barras agrupadas.
- I7 · ¿Las metas están dentro de lo que recomienda la evidencia? Barras apiladas.
- I8 · ¿Los logros ayudan a seguir? Retención a 30 días con y sin logros. Barras.
"""

from collections.abc import Callable
from datetime import date, datetime, timedelta
from typing import Any

import numpy as np
import pandas as pd

from kaizen.etl.extraccion import DatosOrigen
from kaizen.etl.laboratorio import DIAS_VENTANA, asociaciones
from kaizen.etl.transformacion import K_MINIMO, instante

ZONAS = ["bajo", "optimo", "alto", "excesivo", "sin_referencia"]


def _r(valor: float | None, decimales: int = 1) -> float | None:
    return None if valor is None or pd.isna(valor) else round(float(valor), decimales)


class GeneradorIndicadores:
    def __init__(
        self,
        origen: DatosOrigen,
        dias: pd.DataFrame,
        usuario_dia: pd.DataFrame,
        senales: pd.DataFrame,
        hoy: date,
        datos_sinteticos: bool,
        ahora: datetime,
    ) -> None:
        self.o = origen
        self.dias = dias
        self.ud = usuario_dia
        self.senales = senales
        self.hoy = hoy
        self.ayer = hoy - timedelta(days=1)
        self.sinteticos = datos_sinteticos
        self.ahora = ahora

    def _doc(
        self,
        codigo: str,
        titulo: str,
        pregunta: str,
        grafica: str,
        origen: str,
        desde: date,
        series: list[dict[str, Any]],
        ejes: dict[str, str],
        nota: str | None = None,
    ) -> dict[str, Any]:
        """`nota`: explica en palabras por qué falta un grupo o la serie está vacía."""
        return {
            "_id": codigo,
            "codigo": codigo,
            "titulo": titulo,
            "pregunta": pregunta,
            "grafica": grafica,
            "origen": origen,
            "datos_sinteticos": self.sinteticos,
            "periodo": {"desde": instante(desde), "hasta": instante(self.ayer)},
            "ejes": ejes,
            "series": series,
            "nota": nota,
            "generado_en": self.ahora,
        }

    def todos(self) -> list[dict[str, Any]]:
        metodos: list[Callable[[], dict[str, Any]]] = [
            self.i1,
            self.i2,
            self.i3,
            self.i4,
            self.i5,
            self.i6,
            self.i7,
            self.i8,
        ]
        return [m() for m in metodos]

    def i1(self) -> dict[str, Any]:
        desde = self.hoy - timedelta(days=90)
        ud = self.ud[
            (self.ud["fecha"] >= desde)
            & (self.ud["fecha"] <= self.ayer)
            & (self.ud["programados"] > 0)
        ]
        diario = ud.groupby("fecha").agg(valor=("porcentaje", "mean"), n=("usuario_id", "nunique"))
        diario = diario[diario["n"] >= K_MINIMO]
        semanal = diario["valor"].rolling(7, min_periods=1).mean()
        series = [
            {"etiqueta": f.isoformat(), "valor": _r(v), "semanal": _r(s), "n": int(n)}
            for f, v, s, n in zip(diario.index, diario["valor"], semanal, diario["n"], strict=True)
        ]
        return self._doc(
            "I1",
            "Cumplimiento diario",
            "¿Cuánto cumplen los usuarios sus hábitos, día a día?",
            "lineas",
            "resumen_diario (MongoDB)",
            desde,
            series,
            {"x": "Día", "y": "% de hábitos cumplidos"},
        )

    def i2(self) -> dict[str, Any]:
        h = self.o.habitos[self.o.habitos["activo"]][["habito_id", "usuario_id", "categoria_id"]]
        df = self.o.rachas.merge(h, on="habito_id").merge(self.o.categorias, on="categoria_id")
        series = []
        for categoria, g in df.sort_values("orden").groupby("categoria", sort=False):
            if g["usuario_id"].nunique() < K_MINIMO:
                continue
            q = np.percentile(g["racha_actual"].to_numpy(dtype=float), [0, 25, 50, 75, 100])
            series.append(
                {
                    "etiqueta": categoria,
                    "min": _r(q[0]),
                    "q1": _r(q[1]),
                    "mediana": _r(q[2]),
                    "q3": _r(q[3]),
                    "max": _r(q[4]),
                    "promedio": _r(g["racha_actual"].mean()),
                    "n": len(g),
                }
            )
        return self._doc(
            "I2",
            "Rachas por categoría",
            "¿Qué tan largas son las rachas actuales en cada categoría?",
            "boxplot",
            "racha, habito y categoria (PostgreSQL, vía ETL)",
            self.o.habitos["creado"].min() or self.hoy,
            series,
            {"x": "Categoría", "y": "Racha actual (días)"},
        )

    def i3(self) -> dict[str, Any]:
        desde = self.hoy - timedelta(days=7)
        ud = self.ud[
            (self.ud["fecha"] >= desde) & (self.ud["fecha"] <= self.ayer) & self.ud["activo"]
        ]
        diario = ud.groupby(["region", "fecha"])["usuario_id"].nunique()
        promedio = diario.groupby("region").mean()
        registrados = self.o.usuarios.groupby("region").size()
        series = [
            {
                "etiqueta": region,
                "valor": _r(promedio.get(region, 0.0)),
                "registrados": int(registrados.get(region, 0)),
            }
            for region in ["MX-NORTE", "MX-CENTRO-SUR", "LATAM"]
            if registrados.get(region, 0) >= K_MINIMO
        ]
        return self._doc(
            "I3",
            "Usuarios activos por región",
            "¿Cuántos usuarios activos tiene cada región (fragmento de la base)?",
            "barras",
            "metricas_globales (MongoDB)",
            desde,
            series,
            {"x": "Región", "y": "Usuarios activos (promedio diario, 7 días)"},
        )

    def _cumplimiento(
        self, por_habito: dict[str, pd.DataFrame], habito: str, desde: date, hasta: date
    ) -> float | None:
        g = por_habito.get(habito)
        if g is None:
            return None
        v = g[(g["fecha"] >= desde) & (g["fecha"] <= hasta) & g["programado"]]
        return None if len(v) < 3 else float(v["cumplido"].mean() * 100)

    def i4(self) -> dict[str, Any]:
        s = self.o.sugerencias
        todas = s[(s["estado"] == "aceptada") & s["resuelta"].notna()]
        aceptadas = todas[todas["resuelta"] <= self.hoy - timedelta(days=14)]
        por_habito = {str(k): g for k, g in self.dias.groupby("habito_id")}
        usuarios = dict(zip(self.o.habitos["habito_id"], self.o.habitos["usuario_id"], strict=True))
        filas = []
        for a in aceptadas.itertuples(index=False):
            antes = self._cumplimiento(
                por_habito,
                a.habito_id,
                a.resuelta - timedelta(days=14),
                a.resuelta - timedelta(days=1),
            )
            despues = self._cumplimiento(
                por_habito, a.habito_id, a.resuelta, a.resuelta + timedelta(days=13)
            )
            if antes is not None and despues is not None:
                filas.append((a.tipo, a.motivo, antes, despues, usuarios.get(a.habito_id)))
        df = pd.DataFrame(filas, columns=["tipo", "motivo", "antes", "despues", "usuario_id"])
        series = []
        for (tipo, motivo), g in df.groupby(["tipo", "motivo"]):
            if g["usuario_id"].nunique() < K_MINIMO:
                continue
            series.append(
                {
                    "etiqueta": f"{TIPOS.get(tipo, tipo)} · {MOTIVOS.get(motivo, motivo)}",
                    "tipo": tipo,
                    "motivo": motivo,
                    "antes": _r(g["antes"].mean()),
                    "despues": _r(g["despues"].mean()),
                    "n": len(g),
                }
            )
        nota = None
        if not series and len(todas):
            nota = (
                f"Hay {len(todas)} ajustes aceptados, pero {len(todas) - len(aceptadas)} "
                "todavía no cumplen 14 días desde que se aceptaron (hacen falta para comparar). "
                f"El más reciente es del {todas['resuelta'].max():%d-%m-%Y}: "
                "el indicador se llena solo."
            )
        return self._doc(
            "I4",
            "Efecto de la Escalera",
            "¿Cambia el cumplimiento después de aceptar un micro-paso?",
            "barras_agrupadas",
            "sugerencia_ajuste y registro (PostgreSQL, vía ETL)",
            self.hoy - timedelta(days=120),
            series,
            {"x": "Ajuste aceptado", "y": "% de cumplimiento (14 días)"},
            nota,
        )

    def i5(self) -> dict[str, Any]:
        desde = self.hoy - timedelta(days=DIAS_VENTANA)
        senales_de: dict[str, dict[date, tuple[int, int]]] = {}
        for s in self.senales.itertuples(index=False):
            senales_de.setdefault(s.usuario_id, {})[s.fecha] = (int(s.animo), int(s.energia))
        dias_de = {
            str(u): g
            for u, g in self.dias[self.dias["usuario_id"].isin(senales_de.keys())].groupby(
                "usuario_id"
            )
        }
        filas = []
        for usuario, sen in senales_de.items():
            g = dias_de.get(usuario)
            if g is None:
                continue
            for a in asociaciones(g, sen, desde, self.ayer):
                filas.append((a.categoria, a.variable, a.delta))
        df = pd.DataFrame(filas, columns=["categoria", "variable", "delta"])
        orden = list(self.o.categorias.sort_values("orden")["categoria"])
        series = []
        for (categoria, variable), g in df.groupby(["categoria", "variable"]):
            if len(g) >= K_MINIMO:
                series.append(
                    {
                        "etiqueta": categoria,
                        "variable": variable,
                        "valor": _r(g["delta"].mean(), 2),
                        "n": len(g),
                    }
                )
        series.sort(
            key=lambda x: (
                orden.index(x["etiqueta"]) if x["etiqueta"] in orden else 99,
                x["variable"],
            )
        )
        return self._doc(
            "I5",
            "Hábitos, ánimo y energía",
            "¿Qué categorías acompañan días con más ánimo o energía? (asociación, no causa)",
            "mapa_calor",
            "resumen_diario con señales (MongoDB)",
            desde,
            series,
            {"x": "Variable", "y": "Categoría", "valor": "Diferencia promedio (puntos de 1 a 5)"},
        )

    def i6(self) -> dict[str, Any]:
        series = []
        for n in (30, 60, 90):
            dia_n = self.dias[self.dias["dias_desde_creacion"] == n][
                ["habito_id", "usuario_id", "capsula_objetivo"]
            ]
            semana = self.dias[
                (self.dias["dias_desde_creacion"] > n - 7) & (self.dias["dias_desde_creacion"] <= n)
            ]
            activos = set(semana[semana["cumplido"]]["habito_id"])
            dia_n = dia_n.assign(
                activo=dia_n["habito_id"].isin(activos), capsula=dia_n["capsula_objetivo"].notna()
            )
            fila: dict[str, Any] = {"etiqueta": f"{n} días"}
            for nombre, con in (("con_capsula", True), ("sin_capsula", False)):
                g = dia_n[dia_n["capsula"] == con]
                ok = g["usuario_id"].nunique() >= K_MINIMO
                fila[nombre] = _r(g["activo"].mean() * 100) if ok else None
                fila[f"n_{nombre}"] = len(g) if ok else 0
            series.append(fila)
        return self._doc(
            "I6",
            "Retención con cápsula",
            "¿Siguen activos los hábitos con cápsula más que los que no la tienen?",
            "barras_agrupadas",
            "resumen_diario (MongoDB)",
            self.hoy - timedelta(days=120),
            series,
            {"x": "Días desde que se creó el hábito", "y": "% de hábitos que siguen activos"},
        )

    def i7(self) -> dict[str, Any]:
        h = self.o.habitos[self.o.habitos["activo"]][["habito_id", "usuario_id", "subcategoria_id"]]
        df = (
            h.merge(self.o.evidencia, on="habito_id", how="left")
            .merge(self.o.subcategorias, on="subcategoria_id")
            .merge(self.o.categorias[["categoria_id", "categoria", "orden"]], on="categoria_id")
        )
        df["zona"] = df["zona"].fillna("sin_referencia")
        series = []
        for (categoria, subcategoria), g in df.sort_values(["orden", "subcategoria"]).groupby(
            ["categoria", "subcategoria"], sort=False
        ):
            if g["usuario_id"].nunique() < K_MINIMO:
                continue
            conteo = g["zona"].value_counts()
            fila: dict[str, Any] = {"etiqueta": subcategoria, "categoria": categoria, "n": len(g)}
            fila.update({z: int(conteo.get(z, 0)) for z in ZONAS})
            series.append(fila)
        return self._doc(
            "I7",
            "Metas y evidencia",
            "¿Qué tan cerca de lo recomendado por la evidencia están las metas?",
            "barras_apiladas",
            "v_habito_evidencia (PostgreSQL, vía ETL)",
            self.ayer,
            series,
            {"x": "Hábitos activos", "y": "Subcategoría"},
        )

    def i8(self) -> dict[str, Any]:
        u = self.o.usuarios[self.o.usuarios["registro"] <= self.hoy - timedelta(days=30)]
        logros = self.o.logros.merge(u[["usuario_id", "registro"]], on="usuario_id")
        limite = logros["registro"].map(lambda d: d + timedelta(days=13))
        tempranos = set(logros[logros["obtenido"] <= limite]["usuario_id"])
        activo = self.ud[self.ud["activo"]].merge(u[["usuario_id", "registro"]], on="usuario_id")
        dias = (pd.to_datetime(activo["fecha"]) - pd.to_datetime(activo["registro"])).dt.days
        retenidos = set(activo[(dias >= 23) & (dias <= 30)]["usuario_id"])
        series = []
        for etiqueta, con in (("Con logros", True), ("Sin logros", False)):
            g = u[u["usuario_id"].isin(tempranos) == con]
            if len(g) >= K_MINIMO:
                series.append(
                    {
                        "etiqueta": etiqueta,
                        "valor": _r(g["usuario_id"].isin(retenidos).mean() * 100),
                        "n": len(g),
                    }
                )
        nota = None
        if len(series) < 2:
            con_logro = int(u["usuario_id"].isin(tempranos).sum())
            nota = (
                f"Solo {con_logro} usuarios con 30 días o más ganaron un logro en sus primeras "
                f"2 semanas; se necesitan {K_MINIMO} para mostrar el grupo sin identificar a nadie."
            )
        return self._doc(
            "I8",
            "Retención y logros",
            "¿Siguen activos a los 30 días quienes ganaron un logro en sus primeras 2 semanas?",
            "barras",
            "logro_usuario y registro (PostgreSQL, vía ETL)",
            self.hoy - timedelta(days=120),
            series,
            {"x": "Usuarios", "y": "% activos en su cuarta semana"},
            nota,
        )

    def resumen(self) -> dict[str, Any]:
        """KPIs del panel: el último día completo (ayer) contra el mismo día de una semana antes."""

        def activos(dia: date) -> pd.DataFrame:
            return self.ud[(self.ud["fecha"] == dia) & self.ud["activo"]]

        hoy_u, antes_u = activos(self.ayer), activos(self.ayer - timedelta(days=7))
        variacion = None
        if len(antes_u):
            variacion = _r((len(hoy_u) - len(antes_u)) / len(antes_u) * 100)
        r = self.o.registros
        semana = r[(r["fecha"] >= self.hoy - timedelta(days=7)) & (r["fecha"] <= self.ayer)]
        sen = self.senales[
            (self.senales["fecha"] >= self.hoy - timedelta(days=7))
            & (self.senales["fecha"] <= self.ayer)
        ]
        registrados = self.o.usuarios.groupby("region").size()
        por_region = []
        for region in ["MX-NORTE", "MX-CENTRO-SUR", "LATAM"]:
            g = hoy_u[hoy_u["region"] == region]
            por_region.append(
                {
                    "region": region,
                    "registrados": int(registrados.get(region, 0)),
                    "usuarios_activos": len(g) if len(g) >= K_MINIMO else None,
                    "cumplimiento": _r(g["porcentaje"].mean()) if len(g) >= K_MINIMO else None,
                }
            )
        return {
            "dia": instante(self.ayer),
            "usuarios_registrados": len(self.o.usuarios),
            "usuarios_activos": len(hoy_u),
            "variacion": variacion,
            "cumplimiento_global": _r(hoy_u["porcentaje"].mean()),
            "habitos_activos": int(self.o.habitos["activo"].sum()),
            "checkins_7d": len(semana),
            "senales_7d": len(sen),
            "capsulas_selladas": int((self.o.capsulas["estado"] == "sellada").sum()),
            "logros_otorgados": len(self.o.logros),
            "por_region": por_region,
        }


TIPOS: dict[str, str] = {"subir": "Subir", "bajar": "Bajar"}
MOTIVOS: dict[str, str] = {
    "cumplimiento_alto": "constancia alta",
    "cumplimiento_bajo": "constancia baja",
    "excede_maximo": "meta excesiva",
}
