"""Adaptador de MongoDB: los filtros exactos, la proyección sin _id y el 503 si no responde.

Usa una "base" falsa con la misma forma que la de pymongo (base[coleccion].find_one) y un
MongoClient real apuntando a un puerto cerrado, para comprobar que en ~2 s da AnaliticaNoDisponible.
"""

import time
from typing import Any

import pytest
from pymongo.errors import ServerSelectionTimeoutError

from kaizen.dominio.excepciones import AnaliticaNoDisponible
from kaizen.infraestructura.mongo.analitica import (
    BASE,
    FuenteAnaliticaMongo,
    FuenteApagada,
    crear_cliente,
)


class ColeccionFalsa:
    def __init__(self, respuesta: Any = None, error: Exception | None = None) -> None:
        self.respuesta, self.error = respuesta, error
        self.llamadas: list[tuple[dict[str, Any], dict[str, int]]] = []

    def find_one(self, filtro: dict[str, Any], proyeccion: dict[str, int]) -> Any:
        self.llamadas.append((filtro, proyeccion))
        if self.error:
            raise self.error
        return self.respuesta


class BaseFalsa(dict[str, ColeccionFalsa]):
    pass


def test_panel_pide_el_documento_actual_sin_id() -> None:
    col = ColeccionFalsa({"generado_en": "x"})
    fuente = FuenteAnaliticaMongo(BaseFalsa(panel_admin=col))  # type: ignore[arg-type]
    assert fuente.panel() == {"generado_en": "x"}
    assert col.llamadas == [({"_id": "actual"}, {"_id": 0})]


def test_perspectivas_filtra_por_seudonimo_y_semana() -> None:
    col = ColeccionFalsa(None)
    fuente = FuenteAnaliticaMongo(BaseFalsa(perspectivas_semanales=col))  # type: ignore[arg-type]
    assert fuente.perspectivas("abc123", "2026-W47") is None
    assert col.llamadas == [
        ({"usuario_sdn": "abc123", "semana": "2026-W47"}, {"_id": 0, "usuario_sdn": 0})
    ]


def test_error_de_pymongo_es_analitica_no_disponible() -> None:
    col = ColeccionFalsa(error=ServerSelectionTimeoutError("sin servidor"))
    fuente = FuenteAnaliticaMongo(BaseFalsa(panel_admin=col))  # type: ignore[arg-type]
    with pytest.raises(AnaliticaNoDisponible):
        fuente.panel()


def test_fuente_apagada_siempre_503() -> None:
    with pytest.raises(AnaliticaNoDisponible):
        FuenteApagada().panel()
    with pytest.raises(AnaliticaNoDisponible):
        FuenteApagada().perspectivas("x", "2026-W47")


def test_cliente_real_sin_servidor_falla_en_unos_2_segundos() -> None:
    cliente = crear_cliente("mongodb://127.0.0.1:9/", "sin-uso")  # puerto 9: nadie escucha
    try:
        assert cliente.options.server_selection_timeout == 2
        inicio = time.monotonic()
        with pytest.raises(AnaliticaNoDisponible):
            FuenteAnaliticaMongo(cliente[BASE]).panel()
        assert time.monotonic() - inicio < 5
    finally:
        cliente.close()
