"""Las gráficas del reporte: una clase por tipo de gráfica con el patrón de método plantilla.

`GraficaBase` fija los pasos (lienzo, estilo, dibujo, títulos, pie con la fuente y "datos
sintéticos") y cada subclase solo implementa `dibujar`. La misma figura se guarda como archivo
(`generar`, el ETL en el HomeLab) o se devuelve como PNG en memoria (`png`, la API para la app).
Los colores son los de la app (marino, azul, verde de progreso, teal de bienestar) y cada serie se
distingue también por forma o etiqueta, no solo por color.
"""

import io
import textwrap
from abc import ABC, abstractmethod
from collections.abc import Iterable
from datetime import datetime
from pathlib import Path
from typing import Any, ClassVar

import matplotlib

matplotlib.use("Agg")

import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
from matplotlib.axes import Axes  # noqa: E402
from matplotlib.figure import Figure  # noqa: E402

MARINO = "#1B2A5E"
AZUL = "#2F4A9A"
AZUL_CLARO = "#7F9BE0"
VERDE = "#047857"
TEAL = "#0F766E"
AMBAR = "#B45309"
ROJO = "#B3261E"
GRIS = "#6B7280"
GRIS_CLARO = "#C9D1E3"
TEXTO = "#121A3A"

COLORES_ZONA = {
    "bajo": (AZUL_CLARO, "Por debajo"),
    "optimo": (VERDE, "Óptimo"),
    "alto": (AMBAR, "Más de lo necesario"),
    "excesivo": (ROJO, "Excesivo"),
    "sin_referencia": (GRIS_CLARO, "Sin rango científico"),
}


def _fecha(valor: Any) -> str:
    """dd-mm-aaaa. Acepta el datetime del ETL o el texto ISO que devuelve la API ("2026-11-27",
    "2026-11-28T18:20:04Z")."""
    if isinstance(valor, str):
        try:
            return datetime.fromisoformat(valor).strftime("%d-%m-%Y")
        except ValueError:
            return valor
    return valor.strftime("%d-%m-%Y") if isinstance(valor, datetime) else str(valor)


class GraficaBase(ABC):
    tipo: ClassVar[str]
    tamano: ClassVar[tuple[float, float]] = (10, 5.6)

    def generar(self, indicador: dict[str, Any], carpeta: Path) -> Path:
        """Guarda la gráfica como `<carpeta>/<codigo>.png` (el ETL, para el reporte técnico)."""
        carpeta.mkdir(parents=True, exist_ok=True)
        destino = carpeta / f"{indicador['codigo']}.png"
        destino.write_bytes(self.png(indicador))
        return destino

    def png(self, indicador: dict[str, Any]) -> bytes:
        """La misma gráfica como PNG en memoria (GET /admin/analitica/graficas/{codigo})."""
        fig = self.figura(indicador)
        try:
            salida = io.BytesIO()
            fig.savefig(salida, format="png", bbox_inches="tight", facecolor="white")
            return salida.getvalue()
        finally:
            plt.close(fig)

    def figura(self, indicador: dict[str, Any]) -> Figure:
        """Método plantilla: los pasos son siempre los mismos; solo `dibujar` cambia.

        Quien la pide la cierra (`plt.close`) después de guardarla.
        """
        fig, ax = plt.subplots(figsize=self.tamano, dpi=120)
        try:
            self._estilo(fig, ax)
            if indicador.get("series"):
                self.dibujar(ax, indicador)
            else:
                ax.text(
                    0.5,
                    0.5,
                    "Sin datos suficientes todavía",
                    ha="center",
                    va="center",
                    color=GRIS,
                    transform=ax.transAxes,
                )
                ax.set_xticks([])
                ax.set_yticks([])
            if indicador.get("nota"):
                ax.text(
                    0.5,
                    0.42 if not indicador.get("series") else 1.0,
                    textwrap.fill(str(indicador["nota"]), 90),
                    ha="center",
                    va="top",
                    fontsize=8.5,
                    color=TEXTO,
                    transform=ax.transAxes,
                    bbox={"boxstyle": "round", "facecolor": "#FFF4DB", "edgecolor": "none"},
                )
            self._titulos(fig, ax, indicador)
        except Exception:
            plt.close(fig)
            raise
        return fig

    @abstractmethod
    def dibujar(self, ax: Axes, indicador: dict[str, Any]) -> None: ...

    @staticmethod
    def _estilo(fig: Figure, ax: Axes) -> None:
        for lado in ("top", "right"):
            ax.spines[lado].set_visible(False)
        for lado in ("left", "bottom"):
            ax.spines[lado].set_color(GRIS_CLARO)
        ax.tick_params(colors=TEXTO, labelsize=9)
        ax.grid(axis="y", color="#EEF0F6", linewidth=1)
        ax.set_axisbelow(True)

    @staticmethod
    def _titulos(fig: Figure, ax: Axes, ind: dict[str, Any]) -> None:
        fig.suptitle(
            f"{ind['codigo']} · {ind['titulo']}",
            x=0.01,
            ha="left",
            fontsize=14,
            fontweight="bold",
            color=TEXTO,
        )
        ax.set_title(ind.get("pregunta", ""), loc="left", fontsize=10, color=GRIS)
        ejes = ind.get("ejes", {})
        ax.set_xlabel(ejes.get("x", ""), color=TEXTO)
        ax.set_ylabel(ejes.get("y", ""), color=TEXTO)
        periodo = ind.get("periodo", {})
        partes = [
            f"Fuente: {ind.get('origen', '')}",
            f"Periodo: {_fecha(periodo.get('desde'))} a {_fecha(periodo.get('hasta'))}",
            f"Generado: {_fecha(ind.get('generado_en'))}",
        ]
        if ind.get("datos_sinteticos"):
            partes.append("DATOS SINTÉTICOS")
        fig.text(0.01, -0.02, "  ·  ".join(partes), fontsize=7.5, color=GRIS, ha="left")


class GraficaLineas(GraficaBase):
    tipo = "lineas"

    def dibujar(self, ax: Axes, ind: dict[str, Any]) -> None:
        s = ind["series"]
        x = np.arange(len(s))
        ax.plot(
            x,
            [p["valor"] for p in s],
            color=AZUL_CLARO,
            linewidth=1,
            marker="o",
            markersize=2.5,
            label="Diario",
        )
        ax.plot(
            x, [p["semanal"] for p in s], color=MARINO, linewidth=2.5, label="Promedio de 7 días"
        )
        paso = max(1, len(s) // 8)
        ax.set_xticks(x[::paso], [p["etiqueta"][5:] for p in s][::paso])
        ax.set_ylim(0, 100)
        ax.legend(frameon=False, loc="lower left")


class GraficaBoxplot(GraficaBase):
    tipo = "boxplot"

    def dibujar(self, ax: Axes, ind: dict[str, Any]) -> None:
        cajas = [
            {
                "label": f"{p['etiqueta']}\n(n={p['n']})",
                "whislo": p["min"],
                "q1": p["q1"],
                "med": p["mediana"],
                "q3": p["q3"],
                "whishi": p["max"],
                "mean": p["promedio"],
                "fliers": [],
            }
            for p in ind["series"]
        ]
        ax.bxp(
            cajas,
            showmeans=True,
            patch_artist=True,
            widths=0.55,
            boxprops={"facecolor": AZUL_CLARO, "edgecolor": MARINO},
            medianprops={"color": MARINO, "linewidth": 2},
            meanprops={
                "marker": "D",
                "markerfacecolor": VERDE,
                "markeredgecolor": VERDE,
                "markersize": 5,
            },
            whiskerprops={"color": MARINO},
            capprops={"color": MARINO},
        )


class GraficaBarras(GraficaBase):
    tipo = "barras"

    def dibujar(self, ax: Axes, ind: dict[str, Any]) -> None:
        s = ind["series"]
        barras = ax.bar(
            [p["etiqueta"] for p in s],
            [p["valor"] for p in s],
            color=[AZUL, TEAL, MARINO][: len(s)],
            width=0.55,
        )
        ax.bar_label(
            barras, labels=[self._etiqueta(p) for p in s], padding=3, fontsize=9, color=TEXTO
        )
        ax.margins(y=0.15)

    @staticmethod
    def _etiqueta(p: dict[str, Any]) -> str:
        extra = (
            f" de {p['registrados']}"
            if "registrados" in p
            else f" (n={p['n']})"
            if "n" in p
            else ""
        )
        return f"{p['valor']:g}{extra}"


class GraficaBarrasAgrupadas(GraficaBase):
    tipo = "barras_agrupadas"
    PARES: ClassVar[tuple[tuple[str, str, str, str], ...]] = (
        ("antes", "despues", "14 días antes", "14 días después"),
        ("con_capsula", "sin_capsula", "Con cápsula", "Sin cápsula"),
    )

    def dibujar(self, ax: Axes, ind: dict[str, Any]) -> None:
        s = ind["series"]
        a, b, nombre_a, nombre_b = next(p for p in self.PARES if p[0] in s[0])
        x = np.arange(len(s))
        ancho = 0.38
        va = [p[a] if p[a] is not None else 0 for p in s]
        vb = [p[b] if p[b] is not None else 0 for p in s]
        ba = ax.bar(x - ancho / 2, va, ancho, color=AZUL_CLARO, label=nombre_a, edgecolor=MARINO)
        bb = ax.bar(
            x + ancho / 2, vb, ancho, color=MARINO, label=nombre_b, hatch="//", edgecolor="white"
        )
        ax.bar_label(ba, fmt="%.0f", padding=2, fontsize=8)
        ax.bar_label(bb, fmt="%.0f", padding=2, fontsize=8)
        ax.set_xticks(x, [p["etiqueta"] for p in s], fontsize=8.5)
        ax.set_ylim(0, 110)
        ax.legend(frameon=False, loc="upper right")


class GraficaMapaCalor(GraficaBase):
    tipo = "mapa_calor"
    tamano = (8, 5.6)

    def dibujar(self, ax: Axes, ind: dict[str, Any]) -> None:
        filas = list(dict.fromkeys(p["etiqueta"] for p in ind["series"]))
        columnas = ["animo", "energia"]
        matriz = np.full((len(filas), len(columnas)), np.nan)
        for p in ind["series"]:
            matriz[filas.index(p["etiqueta"]), columnas.index(p["variable"])] = p["valor"]
        limite = max(0.5, float(np.nanmax(np.abs(matriz))) if not np.all(np.isnan(matriz)) else 0.5)
        imagen = ax.imshow(matriz, cmap="PuOr", vmin=-limite, vmax=limite, aspect="auto")
        ax.set_xticks(range(len(columnas)), ["Ánimo", "Energía"])
        ax.set_yticks(range(len(filas)), filas)
        ax.grid(False)
        for i in range(len(filas)):
            for j in range(len(columnas)):
                if not np.isnan(matriz[i, j]):
                    ax.text(
                        j,
                        i,
                        f"{matriz[i, j]:+.2f}",
                        ha="center",
                        va="center",
                        fontsize=11,
                        color=TEXTO,
                        fontweight="bold",
                    )
        ax.figure.colorbar(imagen, ax=ax, label="Diferencia promedio (días con − días sin)")


class GraficaBarrasApiladas(GraficaBase):
    tipo = "barras_apiladas"
    tamano = (11, 6.5)

    def dibujar(self, ax: Axes, ind: dict[str, Any]) -> None:
        s = ind["series"]
        y = np.arange(len(s))
        izquierda = np.zeros(len(s))
        for zona, (color, nombre) in COLORES_ZONA.items():
            valores = np.array([p.get(zona, 0) for p in s], dtype=float)
            ax.barh(
                y,
                valores,
                left=izquierda,
                color=color,
                label=nombre,
                edgecolor="white",
                linewidth=0.5,
            )
            izquierda += valores
        ax.set_yticks(y, [f"{p['etiqueta']} ({p['categoria']})" for p in s], fontsize=8)
        ax.invert_yaxis()
        ax.grid(axis="x", color="#EEF0F6")
        ax.grid(axis="y", visible=False)
        ax.legend(
            frameon=False, ncols=5, loc="upper center", bbox_to_anchor=(0.5, -0.08), fontsize=8
        )


GRAFICAS: dict[str, GraficaBase] = {
    g.tipo: g
    for g in (
        GraficaLineas(),
        GraficaBoxplot(),
        GraficaBarras(),
        GraficaBarrasAgrupadas(),
        GraficaMapaCalor(),
        GraficaBarrasApiladas(),
    )
}


def png(indicador: dict[str, Any]) -> bytes:
    """El PNG de un indicador con la gráfica que dice su campo `grafica` (KeyError si no existe)."""
    return GRAFICAS[indicador["grafica"]].png(indicador)


def generar_todas(indicadores: Iterable[dict[str, Any]], carpeta: Path) -> list[Path]:
    """Una PNG por indicador, con la gráfica que dice su campo `grafica`."""
    return [GRAFICAS[ind["grafica"]].generar(ind, carpeta) for ind in indicadores]
