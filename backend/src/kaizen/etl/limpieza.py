"""Etapa 2 · Limpiar: cada regla separa lo válido de lo que va a cuarentena (con su motivo).

Los datos de PostgreSQL casi siempre llegan limpios (la base lo impide con sus restricciones), pero
el ETL no lo da por hecho: las mismas reglas sirven para archivos importados y para detectar errores
de la base. Reglas (2.ª entrega):

- Duplicados (mismo hábito y día): se conserva el de `registrado_en` más reciente.
- Fecha fuera de rango (futura, antes de crear el hábito o ilegible): cuarentena.
- `cumplido` nulo o con un valor que no se reconoce: cuarentena (se aceptan "sí", "1", "true",
  "x"…).
- Hábito que no existe, o señal de un usuario que no existe: cuarentena.
- Ánimo o energía fuera de 1–5 o nulos: cuarentena (no se recortan).
- Valor atípico (más de 10 veces la meta): se recorta a 10 × la meta y se marca `atipico`.
"""

from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from datetime import date, timedelta
from typing import Any

import pandas as pd

VERDADEROS = {"true", "t", "1", "si", "sí", "s", "x", "yes", "y"}
FALSOS = {"false", "f", "0", "no", "n", ""}


@dataclass(frozen=True)
class Contexto:
    """Lo que algunas reglas necesitan además de la tabla."""

    hoy: date
    creacion_por_habito: dict[str, date]
    meta_por_habito: dict[str, float]
    usuarios: frozenset[str] = frozenset()


class Regla(ABC):
    """Una regla de limpieza: `aplicar(df)` → (df limpio, df rechazado con la columna `motivo`)."""

    tabla: str = "registros"
    nombre: str = ""

    @abstractmethod
    def aplicar(self, df: pd.DataFrame, ctx: Contexto) -> tuple[pd.DataFrame, pd.DataFrame]: ...

    def _separar(
        self, df: pd.DataFrame, malos: "pd.Series[bool]"
    ) -> tuple[pd.DataFrame, pd.DataFrame]:
        rechazados = df[malos].copy()
        rechazados["motivo"] = self.nombre
        return df[~malos].copy(), rechazados


class ReglaDuplicados(Regla):
    nombre = "duplicado"

    def aplicar(self, df: pd.DataFrame, ctx: Contexto) -> tuple[pd.DataFrame, pd.DataFrame]:
        ordenado = df.sort_values("registrado_en", kind="stable")
        malos = ordenado.duplicated(subset=["habito_id", "fecha"], keep="last")
        return self._separar(ordenado, malos)


class ReglaHabitoInexistente(Regla):
    nombre = "habito-inexistente"

    def aplicar(self, df: pd.DataFrame, ctx: Contexto) -> tuple[pd.DataFrame, pd.DataFrame]:
        return self._separar(df, ~df["habito_id"].isin(ctx.creacion_por_habito.keys()))


class ReglaFechaFueraDeRango(Regla):
    nombre = "fecha-fuera-de-rango"

    def aplicar(self, df: pd.DataFrame, ctx: Contexto) -> tuple[pd.DataFrame, pd.DataFrame]:
        limite = ctx.hoy + timedelta(days=1)

        def mala(fila: Any) -> bool:
            fecha = fila.fecha
            if not isinstance(fecha, date):
                return True
            creado = ctx.creacion_por_habito.get(fila.habito_id)
            return fecha > limite or (creado is not None and fecha < creado)

        malos = pd.Series([mala(f) for f in df.itertuples()], index=df.index, dtype=bool)
        return self._separar(df, malos)


class ReglaCumplido(Regla):
    """Normaliza `cumplido` a booleano con un mapa explícito; lo desconocido va a cuarentena."""

    nombre = "cumplido-invalido"

    @staticmethod
    def normalizar(valor: Any) -> bool | None:
        if isinstance(valor, bool):
            return valor
        if valor is None or (isinstance(valor, float) and pd.isna(valor)):
            return None
        texto = str(valor).strip().lower()
        if texto in VERDADEROS:
            return True
        if texto in FALSOS - {""}:
            return False
        return None

    def aplicar(self, df: pd.DataFrame, ctx: Contexto) -> tuple[pd.DataFrame, pd.DataFrame]:
        normal = df["cumplido"].map(self.normalizar)
        limpio, rechazado = self._separar(df, normal.isna())
        limpio["cumplido"] = normal[~normal.isna()].astype(bool)
        return limpio, rechazado


class ReglaAtipicos(Regla):
    """No rechaza: recorta a 10 × la meta y marca la fila."""

    nombre = "atipico"
    factor = 10.0

    def aplicar(self, df: pd.DataFrame, ctx: Contexto) -> tuple[pd.DataFrame, pd.DataFrame]:
        limpio = df.copy()
        tope = limpio["habito_id"].map(ctx.meta_por_habito).astype(float) * self.factor
        atipico = limpio["valor"].notna() & tope.notna() & (limpio["valor"].astype(float) > tope)
        limpio["atipico"] = atipico
        limpio.loc[atipico, "valor"] = tope[atipico]
        return limpio, df.iloc[0:0].assign(motivo=self.nombre)


class ReglaUsuarioInexistente(Regla):
    """Señales importadas de un usuario que no existe (sin lista de usuarios no se revisa)."""

    tabla = "senales"
    nombre = "usuario-inexistente"

    def aplicar(self, df: pd.DataFrame, ctx: Contexto) -> tuple[pd.DataFrame, pd.DataFrame]:
        if not ctx.usuarios:
            return df, df.iloc[0:0].assign(motivo=self.nombre)
        return self._separar(df, ~df["usuario_id"].isin(ctx.usuarios))


class ReglaSenalFueraDeDominio(Regla):
    tabla = "senales"
    nombre = "senal-fuera-de-dominio"

    def aplicar(self, df: pd.DataFrame, ctx: Contexto) -> tuple[pd.DataFrame, pd.DataFrame]:
        animo = pd.to_numeric(df["animo"], errors="coerce")
        energia = pd.to_numeric(df["energia"], errors="coerce")
        malos = ~(animo.between(1, 5) & energia.between(1, 5)) | animo.isna() | energia.isna()
        return self._separar(df, malos)


@dataclass
class ResultadoLimpieza:
    registros: pd.DataFrame
    senales: pd.DataFrame
    cuarentena: pd.DataFrame
    por_regla: dict[str, int] = field(default_factory=dict)
    atipicos: int = 0


class Limpiador:
    """Aplica las reglas en orden. La cuarentena no guarda ids de usuario ni de hábito."""

    REGLAS: tuple[Regla, ...] = (
        ReglaHabitoInexistente(),
        ReglaFechaFueraDeRango(),
        ReglaCumplido(),
        ReglaDuplicados(),
        ReglaAtipicos(),
        ReglaUsuarioInexistente(),
        ReglaSenalFueraDeDominio(),
    )

    def limpiar(
        self, registros: pd.DataFrame, senales: pd.DataFrame, ctx: Contexto
    ) -> ResultadoLimpieza:
        tablas = {"registros": registros.copy(), "senales": senales.copy()}
        rechazos: list[pd.DataFrame] = []
        por_regla: dict[str, int] = {}
        for regla in self.REGLAS:
            limpio, rechazado = regla.aplicar(tablas[regla.tabla], ctx)
            tablas[regla.tabla] = limpio
            por_regla[regla.nombre] = len(rechazado)
            if len(rechazado):
                rechazos.append(rechazado.assign(tabla=regla.tabla))
        if "atipico" not in tablas["registros"]:
            tablas["registros"]["atipico"] = False
        atipicos = int(tablas["registros"]["atipico"].sum())
        por_regla["atipico"] = atipicos
        cuarentena = pd.concat(rechazos, ignore_index=True) if rechazos else pd.DataFrame()
        cuarentena = cuarentena.drop(columns=["usuario_id", "habito_id"], errors="ignore")
        return ResultadoLimpieza(
            registros=tablas["registros"].reset_index(drop=True),
            senales=tablas["senales"].reset_index(drop=True),
            cuarentena=cuarentena,
            por_regla=por_regla,
            atipicos=atipicos,
        )
