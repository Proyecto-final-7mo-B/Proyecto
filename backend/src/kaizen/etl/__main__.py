"""`python -m kaizen.etl`: una corrida completa del ETL. Sale con 0 si todo salió bien y con 1 si
falló.

Nunca imprime secretos: las contraseñas y la llave se leen de archivos y solo se pasan a los
clientes.
"""

import logging
import sys
from datetime import UTC, datetime
from typing import Any

import psycopg
import pymongo
import pymongo.errors

from kaizen.etl.configuracion import ConfiguracionEtl
from kaizen.etl.extraccion import DatosOrigen, ExtractorPostgres
from kaizen.etl.proceso import ProcesoEtl, con_reintentos, registrar_fallo

log = logging.getLogger("kaizen.etl")


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)-7s %(message)s", stream=sys.stdout)
    cfg = ConfiguracionEtl()  # type: ignore[call-arg]  # los secretos llegan como archivos
    ahora = datetime.now(UTC).replace(microsecond=0)
    hoy = cfg.hoy()

    def conectar_pg() -> psycopg.Connection[Any]:
        return psycopg.connect(
            cfg.etl_db_dsn,
            password=cfg.etl_db_password.get_secret_value(),
            application_name="kaizen-etl",
        )

    opciones: dict[str, Any] = {"tlsCAFile": cfg.ca} if cfg.ca else {}
    cliente: pymongo.MongoClient[dict[str, Any]] = pymongo.MongoClient(
        cfg.mongo_url,
        username="kaizen_etl",
        password=cfg.mongo_etl_password.get_secret_value(),
        authSource=cfg.mongo_base,
        serverSelectionTimeoutMS=10_000,
        tz_aware=True,
        **opciones,
    )
    base = cliente[cfg.mongo_base]
    try:
        con_reintentos(
            lambda: cliente.admin.command("ping"), "MongoDB", (pymongo.errors.ConnectionFailure,)
        )
        con_reintentos(lambda: conectar_pg().close(), "PostgreSQL", (psycopg.OperationalError,))
        previo = base["etl_control"].find_one({"_id": "marca"})

        def extraer() -> DatosOrigen:
            return ExtractorPostgres(conectar_pg).extraer()

        proceso = ProcesoEtl(
            extraer,
            base,
            cfg.analitica_hmac_key.get_secret_value(),
            cfg.etl_salidas,
            hoy,
            ahora,
            cfg.datos_sinteticos,
            cfg.etl_cada_horas,
            previo,
        )
        log.info(
            "ETL de Kaizen · %s · corrida %s",
            hoy,
            "completa" if proceso.es_completa() else "incremental",
        )
        etl = proceso.correr()
        log.info("--- ETL terminado en %.1f s · escritos: %s", etl["duracion_s"], etl["escritos"])
        return 0
    except Exception as e:  # noqa: BLE001 - se registra cualquier falla y se sale con 1
        log.exception("--- ETL con falla: %s", type(e).__name__)
        try:
            registrar_fallo(base, ahora, e)
        except Exception:  # noqa: BLE001 - si MongoDB no responde, queda solo en el journal
            log.warning("no se pudo registrar la falla en etl_control")
        return 1
    finally:
        cliente.close()


if __name__ == "__main__":
    sys.exit(main())
