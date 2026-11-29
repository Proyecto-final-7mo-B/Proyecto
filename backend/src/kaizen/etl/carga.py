"""Etapa 5 · Cargar: upserts idempotentes en MongoDB (correr el ETL dos veces deja los mismos
documentos).

Cada colección se escribe con `UpdateOne(llave, {"$set": doc}, upsert=True)` en lotes
(`bulk_write`). Los usuarios que cancelaron su cuenta (ARCO) se borran de `resumen_diario` y
`perspectivas_semanales`; los agregados se quedan porque no identifican a nadie.
"""

from collections.abc import Iterable, Iterator
from itertools import islice
from typing import Any, Protocol

from pymongo import UpdateOne

LOTE = 2_000

LLAVES: dict[str, tuple[str, ...]] = {
    "resumen_diario": ("usuario_sdn", "fecha"),
    "metricas_globales": ("fecha", "region"),
    "perspectivas_semanales": ("usuario_sdn", "semana"),
    "referencias": ("_id",),
    "indicadores": ("_id",),
    "panel_admin": ("_id",),
    "etl_control": ("_id",),
}


class Coleccion(Protocol):
    def bulk_write(self, requests: list[Any], ordered: bool = ...) -> Any: ...

    def delete_many(self, filter: dict[str, Any]) -> Any: ...

    def distinct(self, key: str) -> list[Any]: ...


class Base(Protocol):
    def __getitem__(self, nombre: str) -> Coleccion: ...


def _lotes(documentos: Iterable[dict[str, Any]], tamano: int) -> Iterator[list[dict[str, Any]]]:
    iterador = iter(documentos)
    while lote := list(islice(iterador, tamano)):
        yield lote


class CargadorMongo:
    def __init__(self, base: Base) -> None:
        self._base = base

    def guardar(self, coleccion: str, documentos: Iterable[dict[str, Any]]) -> int:
        llave = LLAVES[coleccion]
        total = 0
        for lote in _lotes(documentos, LOTE):
            operaciones = [
                UpdateOne({campo: doc[campo] for campo in llave}, {"$set": doc}, upsert=True)
                for doc in lote
            ]
            self._base[coleccion].bulk_write(operaciones, ordered=False)
            total += len(operaciones)
        return total

    def borrar_cuentas_canceladas(self, vigentes: set[str]) -> int:
        """Quita a quien ya no existe en PostgreSQL (derecho de cancelación)."""
        borrados = 0
        for coleccion in ("resumen_diario", "perspectivas_semanales"):
            sobran = [s for s in self._base[coleccion].distinct("usuario_sdn") if s not in vigentes]
            if sobran:
                resultado = self._base[coleccion].delete_many({"usuario_sdn": {"$in": sobran}})
                borrados += int(getattr(resultado, "deleted_count", 0))
        return borrados
