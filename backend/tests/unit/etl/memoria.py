"""Piezas en memoria para probar el ETL sin PostgreSQL ni MongoDB."""

from copy import deepcopy
from datetime import date, datetime
from typing import Any

import pandas as pd

from kaizen.etl.extraccion import CONSULTAS, DatosOrigen


class ColeccionMemoria:
    """Lo que usa el cargador de una colección de pymongo: bulk_write, distinct y delete_many."""

    def __init__(self) -> None:
        self.docs: dict[tuple[Any, ...], dict[str, Any]] = {}
        self.llamadas = 0

    def bulk_write(self, requests: list[Any], ordered: bool = True) -> None:
        self.llamadas += 1
        for op in requests:
            filtro, cambio = op._filter, op._doc["$set"]
            llave = tuple(sorted(filtro.items()))
            actual = self.docs.setdefault(llave, {})
            actual.update(deepcopy(cambio))

    def distinct(self, key: str) -> list[Any]:
        return sorted({d[key] for d in self.docs.values() if key in d})

    def delete_many(self, filtro: dict[str, Any]) -> Any:
        campo, condicion = next(iter(filtro.items()))
        quitar = [k for k, d in self.docs.items() if d.get(campo) in condicion["$in"]]
        for k in quitar:
            del self.docs[k]

        class Resultado:
            deleted_count = len(quitar)

        return Resultado()

    def todos(self) -> list[dict[str, Any]]:
        return list(self.docs.values())

    def uno(self, **filtro: Any) -> dict[str, Any] | None:
        return next(
            (d for d in self.docs.values() if all(d.get(k) == v for k, v in filtro.items())), None
        )


class BaseMemoria:
    def __init__(self) -> None:
        self.colecciones: dict[str, ColeccionMemoria] = {}

    def __getitem__(self, nombre: str) -> ColeccionMemoria:
        return self.colecciones.setdefault(nombre, ColeccionMemoria())


def vacios() -> dict[str, pd.DataFrame]:
    """Un DataFrame vacío por tabla, con las columnas que da cada consulta."""
    columnas = {
        "usuarios": ["usuario_id", "region", "registro"],
        "categorias": ["categoria_id", "categoria_clave", "categoria", "orden"],
        "subcategorias": [
            "subcategoria_id",
            "subcategoria_clave",
            "subcategoria",
            "sentido",
            "categoria_id",
        ],
        "unidades": ["subcategoria_id", "unidad", "factor_a_base"],
        "habitos": [
            "habito_id",
            "usuario_id",
            "region",
            "categoria_id",
            "subcategoria_id",
            "frecuencia_tipo",
            "dias_semana",
            "veces_semana",
            "meta",
            "unidad",
            "creado",
            "activo",
            "prioridad",
        ],
        "registros": [
            "habito_id",
            "usuario_id",
            "fecha",
            "cumplido",
            "valor",
            "origen",
            "registrado_en",
        ],
        "senales": ["usuario_id", "fecha", "animo", "energia"],
        "niveles": ["habito_id", "nivel", "meta", "vigente_desde"],
        "rachas": ["habito_id", "racha_actual", "racha_maxima"],
        "capsulas": ["habito_id", "usuario_id", "racha_objetivo", "estado", "creada", "abierta"],
        "sugerencias": ["habito_id", "tipo", "motivo", "estado", "resuelta"],
        "logros": ["usuario_id", "logro_clave", "obtenido"],
        "evidencia": ["habito_id", "zona"],
        "referencias": [
            "subcategoria_clave",
            "subcategoria",
            "sentido",
            "categoria_clave",
            "periodo",
            "unidad_base",
            "optimo_desde",
            "optimo_hasta",
            "maximo",
            "piso_bajada",
            "cita",
            "fuentes",
            "url",
            "confianza",
            "nota",
        ],
    }
    assert set(columnas) == set(CONSULTAS)
    return {k: pd.DataFrame(columns=v) for k, v in columnas.items()}


FECHAS = {
    "registro",
    "creado",
    "fecha",
    "vigente_desde",
    "creada",
    "abierta",
    "resuelta",
    "obtenido",
}


def desde_csv(carpeta: Any) -> DatosOrigen:
    """Lee las tablas exportadas con `COPY (consulta) TO STDOUT WITH CSV HEADER`."""
    tablas = {}
    for nombre in CONSULTAS:
        df = pd.read_csv(f"{carpeta}/{nombre}.csv", dtype=str, keep_default_na=False)
        for col in df.columns:
            if col in FECHAS:
                df[col] = [date.fromisoformat(v) if v else None for v in df[col]]
            elif col == "registrado_en":
                df[col] = [datetime.fromisoformat(v) for v in df[col]]
            elif col in {"activo", "cumplido"}:
                df[col] = df[col] == "t"
            elif col in {
                "meta",
                "valor",
                "factor_a_base",
                "optimo_desde",
                "optimo_hasta",
                "maximo",
                "piso_bajada",
            }:
                df[col] = pd.to_numeric(df[col].replace("", None))
            elif col in {
                "animo",
                "energia",
                "nivel",
                "racha_actual",
                "racha_maxima",
                "racha_objetivo",
                "orden",
                "prioridad",
                "dias_semana",
                "veces_semana",
            }:
                df[col] = pd.to_numeric(df[col].replace("", None)).astype("Int64")
            else:
                df[col] = df[col].replace("", None)
        tablas[nombre] = df
    return DatosOrigen(**tablas)
