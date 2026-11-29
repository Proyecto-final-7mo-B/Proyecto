"""`python -m kaizen.tareas <tarea>`: corre una tarea en su propia transacción.

Imprime una línea JSON con el resultado (queda en el journal de systemd). Sale con 1 si la tarea
falló o si `verificar-rachas` encontró rachas que no coincidían (para que systemd lo marque).
"""

import argparse
import json
import logging
import sys
from collections.abc import Callable, Sequence
from datetime import UTC, datetime
from typing import Any

import psycopg
from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict

from kaizen.tareas.tareas import TAREAS, Conexion

log = logging.getLogger("kaizen.tareas")


class ConfiguracionTareas(BaseSettings):
    """En nodo1 vienen de `/etc/kaizen/tareas.env` (la contraseña nunca va en la cadena)."""

    model_config = SettingsConfigDict(
        env_prefix="KAIZEN_", env_file=".env", env_file_encoding="utf-8", extra="ignore"
    )

    tareas_db_conninfo: str = (
        "host=localhost port=5432 dbname=kaizen user=kaizen_tareas "
        "application_name=kaizen-tareas options='-c search_path=kaizen'"
    )
    tareas_db_password: SecretStr


def conectar_desde_entorno() -> psycopg.Connection[Any]:
    cfg = ConfiguracionTareas()  # type: ignore[call-arg]  # la contraseña viene del entorno
    return psycopg.connect(
        cfg.tareas_db_conninfo,
        password=cfg.tareas_db_password.get_secret_value(),
        autocommit=True,  # la tarea abre su propia transacción con conn.transaction()
    )


def main(
    argv: Sequence[str] | None = None,
    conectar: Callable[[], Any] = conectar_desde_entorno,
    ahora: Callable[[], datetime] = lambda: datetime.now(UTC),
) -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)-7s %(message)s", stream=sys.stdout)
    parser = argparse.ArgumentParser(prog="python -m kaizen.tareas", description=__doc__)
    parser.add_argument("tarea", choices=sorted(TAREAS))
    args = parser.parse_args(argv)
    hoy = ahora().date()
    try:
        with conectar() as conn:
            conn.execute("SELECT set_config('TimeZone', 'UTC', false)")
            with conn.transaction():
                conexion: Conexion = conn
                resultado = TAREAS[args.tarea](conexion, hoy)
    except Exception as e:  # noqa: BLE001 - cualquier falla se reporta y sale con 1
        log.exception("tarea %s con falla: %s", args.tarea, type(e).__name__)
        print(json.dumps({"tarea": args.tarea, "ok": False, "error": type(e).__name__}), flush=True)
        return 1
    linea = {
        "tarea": resultado.tarea,
        "fecha": hoy.isoformat(),
        "ok": resultado.ok,
        **resultado.datos,
    }
    if resultado.aviso:
        linea["aviso"] = resultado.aviso
        log.warning(resultado.aviso)
    print(json.dumps(linea, ensure_ascii=False), flush=True)
    return 0 if resultado.ok else 1


if __name__ == "__main__":
    sys.exit(main())
