"""Archivos del ETL en CSV y JSON, siempre con administradores de contexto (`with`).

- **Entrada** (`<salidas>/entrada/`): registros y señales importados (`registros*.csv|json` y
  `senales*.csv|json`), por ejemplo de otra app o de una captura en papel. Se leen en cada corrida y
  pasan por las mismas reglas de limpieza que los de PostgreSQL: lo que no cumple va a cuarentena.
- **Salida** (`<salidas>/exportes/`, `calidad/`, `cuarentena/`): el panel en JSON, los indicadores y
  las regiones en CSV, el reporte de calidad y la cuarentena. Se escriben con `EscrituraAtomica`:
  primero a un temporal y al final se reemplaza el destino; nadie lee un archivo a medias y una
  falla no borra el anterior.
"""

import csv
import json
import logging
import os
import tempfile
import time
from collections.abc import Iterable, Mapping, Sequence
from datetime import UTC, date, datetime
from decimal import Decimal
from pathlib import Path
from types import TracebackType
from typing import IO, Any, Literal

import pandas as pd

log = logging.getLogger("kaizen.etl")

EPOCA = datetime(
    1970, 1, 1, tzinfo=UTC
)  # registrado_en de un importado sin fecha: pierde contra la base


def _serializable(valor: Any) -> Any:
    if isinstance(valor, datetime | date):
        return valor.isoformat()
    if isinstance(valor, Decimal):
        return float(valor)
    return str(valor)


class EscrituraAtomica:
    """`with EscrituraAtomica(ruta) as f:` escribe en un temporal de la misma carpeta.

    Si todo salió bien, lo pone en el lugar del destino con `os.replace` (operación atómica). Si hay
    una excepción, borra el temporal y deja intacto el archivo anterior.
    """

    def __init__(self, destino: Path, newline: str | None = None) -> None:
        self.destino = destino
        self._newline = newline
        self._archivo: IO[str] | None = None
        self._temporal: Path | None = None

    def __enter__(self) -> IO[str]:
        self.destino.parent.mkdir(parents=True, exist_ok=True)
        descriptor, nombre = tempfile.mkstemp(
            prefix=f".{self.destino.name}.", dir=self.destino.parent
        )
        self._temporal = Path(nombre)
        self._archivo = os.fdopen(descriptor, "w", encoding="utf-8", newline=self._newline)
        return self._archivo

    def __exit__(
        self,
        tipo: type[BaseException] | None,
        error: BaseException | None,
        rastro: TracebackType | None,
    ) -> Literal[False]:
        if self._archivo is None or self._temporal is None:
            raise RuntimeError("EscrituraAtomica se usa con `with`")
        self._archivo.close()
        if tipo is None:
            os.replace(self._temporal, self.destino)
        else:
            self._temporal.unlink(missing_ok=True)
        return False  # nunca se traga la excepción


def _celda(valor: Any) -> Any:
    """Fechas, instantes y decimales en texto; lo demás tal cual (None queda vacío)."""
    return _serializable(valor) if isinstance(valor, datetime | date | Decimal) else valor


def escribir_json(destino: Path, datos: Any) -> None:
    with EscrituraAtomica(destino) as archivo:
        json.dump(datos, archivo, ensure_ascii=False, indent=2, default=_serializable)


def leer_json(origen: Path) -> Any:
    with open(origen, encoding="utf-8") as archivo:
        return json.load(archivo)


def escribir_csv(destino: Path, filas: Iterable[Mapping[str, Any]], columnas: Sequence[str]) -> int:
    """CSV con encabezado; lo que falte en una fila queda vacío. Regresa cuántas filas escribió."""
    total = 0
    with EscrituraAtomica(destino, newline="") as archivo:
        escritor = csv.DictWriter(archivo, fieldnames=list(columnas), extrasaction="ignore")
        escritor.writeheader()
        for fila in filas:
            escritor.writerow({k: _celda(v) for k, v in fila.items()})
            total += 1
    return total


def leer_csv(origen: Path) -> list[dict[str, str]]:
    with open(origen, newline="", encoding="utf-8") as archivo:
        return list(csv.DictReader(archivo))


def _fecha(texto: Any) -> Any:
    """`date` si es ISO válida; si no, el texto (la regla de fechas lo manda a cuarentena)."""
    if isinstance(texto, date):
        return texto
    try:
        return date.fromisoformat(str(texto).strip())
    except ValueError:
        return texto


def _instante(texto: Any) -> datetime:
    try:
        valor = datetime.fromisoformat(str(texto).strip())
    except ValueError:
        return EPOCA
    return valor if valor.tzinfo else valor.replace(tzinfo=UTC)


class LectorArchivos:
    """Registros y señales importados de una carpeta (CSV o JSON, una lista de objetos)."""

    COLUMNAS_REGISTROS = [
        "habito_id",
        "usuario_id",
        "fecha",
        "cumplido",
        "valor",
        "origen",
        "registrado_en",
    ]
    COLUMNAS_SENALES = ["usuario_id", "fecha", "animo", "energia"]

    def __init__(self, carpeta: Path) -> None:
        self.carpeta = carpeta
        self.leidos: list[str] = []
        self.ilegibles: list[str] = []  # los que no se pudieron leer (se omiten y se reportan)

    @staticmethod
    def _leer(ruta: Path) -> list[dict[str, Any]]:
        if ruta.suffix == ".csv":
            return [dict(f) for f in leer_csv(ruta)]
        datos = leer_json(ruta)
        return [dict(f) for f in (datos if isinstance(datos, list) else [])]

    def _filas(self, prefijo: str) -> list[dict[str, Any]]:
        filas: list[dict[str, Any]] = []
        if not self.carpeta.is_dir():
            return filas
        for ruta in sorted(self.carpeta.glob(f"{prefijo}*")):
            if ruta.suffix not in (".csv", ".json"):
                continue
            inicio = time.monotonic()
            try:
                nuevas = self._leer(ruta)
            except (OSError, ValueError, TypeError, csv.Error) as error:
                # Archivo dañado (JSON mal formado, codificación rara, una fila que no es objeto):
                # se anota y se sigue con los demás; un archivo malo no detiene todo el ETL
                self.ilegibles.append(ruta.name)
                log.warning("Archivo de entrada ilegible, se omite: %s (%s)", ruta.name, error)
            else:
                # Solo si se leyó completo: sus filas pasan a la limpieza
                filas += nuevas
                self.leidos.append(ruta.name)
            finally:
                # Siempre, se haya leído o no: queda en la bitácora cuánto tardó
                log.info("Entrada %s revisada en %.3f s", ruta.name, time.monotonic() - inicio)
        return filas

    def registros(self, usuario_de_habito: Mapping[str, str]) -> pd.DataFrame:
        """`cumplido` queda como texto: lo normaliza la limpieza ("sí", "1", "x"…)."""
        filas = [
            {
                "habito_id": str(f.get("habito_id") or "").strip(),
                # El dueño lo dice el hábito, no el archivo; un hábito inexistente va a cuarentena
                "usuario_id": usuario_de_habito.get(str(f.get("habito_id") or "").strip())
                or str(f.get("usuario_id") or "").strip(),
                "fecha": _fecha(f.get("fecha")),
                "cumplido": f.get("cumplido"),
                "valor": pd.to_numeric(f.get("valor") or None, errors="coerce"),
                "origen": "importado",
                "registrado_en": _instante(f.get("registrado_en")),
            }
            for f in self._filas("registros")
        ]
        return pd.DataFrame(filas, columns=self.COLUMNAS_REGISTROS)

    def senales(self) -> pd.DataFrame:
        filas = [
            {
                "usuario_id": str(f.get("usuario_id") or "").strip(),
                "fecha": _fecha(f.get("fecha")),
                "animo": pd.to_numeric(f.get("animo"), errors="coerce"),
                "energia": pd.to_numeric(f.get("energia"), errors="coerce"),
            }
            for f in self._filas("senales")
        ]
        return pd.DataFrame(filas, columns=self.COLUMNAS_SENALES)


def exportar(
    carpeta: Path, panel: Mapping[str, Any], indicadores: Sequence[Mapping[str, Any]]
) -> list[str]:
    """Exportes de cada corrida: panel (JSON), indicadores en formato largo y regiones (CSV)."""
    escribir_json(carpeta / "panel.json", {k: v for k, v in panel.items() if k != "_id"})
    largas = (
        {
            "codigo": ind["codigo"],
            "titulo": ind["titulo"],
            "etiqueta": s.get("etiqueta"),
            "campo": campo,
            "valor": valor,
        }
        for ind in indicadores
        for s in ind.get("series", [])
        for campo, valor in s.items()
        if campo != "etiqueta"
    )
    escribir_csv(
        carpeta / "indicadores.csv", largas, ["codigo", "titulo", "etiqueta", "campo", "valor"]
    )
    escribir_csv(
        carpeta / "regiones.csv",
        panel.get("resumen", {}).get("por_region", []),
        ["region", "registrados", "usuarios_activos", "cumplimiento"],
    )
    return ["panel.json", "indicadores.csv", "regiones.csv"]
