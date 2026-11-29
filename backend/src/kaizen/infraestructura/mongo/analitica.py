"""Lee la analítica que deja el ETL en MongoDB (implementa aplicacion.puertos.FuenteAnalitica).

- Un solo MongoClient para toda la API (pymongo guarda su propio pool de conexiones).
- Usuario kaizen_api: solo lectura de kaizen_analitica.
- serverSelectionTimeoutMS=2000: si el HomeLab está apagado, en 2 s se responde 503.
- Los filtros se arman aquí con valores ya validados (texto), nunca con un dict del cliente:
  así no hay inyección NoSQL (un {"$gt": ""} no puede llegar como filtro).
"""

import logging
from typing import Any

from pymongo import MongoClient
from pymongo.database import Database
from pymongo.errors import PyMongoError

from kaizen.aplicacion.puertos import Objeto
from kaizen.dominio.excepciones import AnaliticaNoDisponible

log = logging.getLogger("kaizen.mongo")
BASE = "kaizen_analitica"
USUARIO = "kaizen_api"
ESPERA_MS = 2000


def crear_cliente(url: str, contrasena: str) -> MongoClient[dict[str, Any]]:
    """El cliente de toda la API. No se conecta aquí: lo hace en la primera consulta."""
    return MongoClient(
        url,
        username=USUARIO,
        password=contrasena,
        authSource=BASE,
        serverSelectionTimeoutMS=ESPERA_MS,
        connectTimeoutMS=ESPERA_MS,
        socketTimeoutMS=5000,
        tz_aware=True,  # las fechas llegan con zona (UTC)
        appname="kaizen-api",
    )


class FuenteAnaliticaMongo:
    def __init__(self, base: Database[dict[str, Any]]) -> None:
        self._base = base

    def _uno(
        self, coleccion: str, filtro: dict[str, str], ocultar: dict[str, int]
    ) -> Objeto | None:
        try:
            doc: Objeto | None = self._base[coleccion].find_one(filtro, ocultar)
        except PyMongoError as error:
            log.warning("MongoDB no responde (%s): %s", coleccion, type(error).__name__)
            raise AnaliticaNoDisponible("MongoDB no responde") from error
        return doc

    def panel(self) -> Objeto | None:
        return self._uno("panel_admin", {"_id": "actual"}, {"_id": 0})

    def perspectivas(self, usuario_sdn: str, semana: str) -> Objeto | None:
        return self._uno(
            "perspectivas_semanales",
            {"usuario_sdn": usuario_sdn, "semana": semana},
            {"_id": 0, "usuario_sdn": 0},
        )


class FuenteApagada:
    """Cuando falta la configuración de MongoDB: la API arranca y la analítica responde 503."""

    def panel(self) -> Objeto | None:
        raise AnaliticaNoDisponible("Falta configurar MongoDB")

    def perspectivas(self, usuario_sdn: str, semana: str) -> Objeto | None:
        raise AnaliticaNoDisponible("Falta configurar MongoDB")
