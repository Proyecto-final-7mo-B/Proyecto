"""Configuración del ETL: variables KAIZEN_* y secretos como archivos (`/run/secretos`).

En el HomeLab las variables vienen de `/opt/kaizen-homelab/etl/etl.env` y los secretos de
`/etc/kaizen-homelab/secretos/etl/` (montados en `/run/secretos`): `kaizen_etl_db_password`,
`kaizen_mongo_etl_password` y `kaizen_analitica_hmac_key`.
"""

from datetime import UTC, date, datetime
from pathlib import Path

from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class ConfiguracionEtl(BaseSettings):
    model_config = SettingsConfigDict(
        env_prefix="KAIZEN_",
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
        secrets_dir="/run/secretos",
    )

    etl_db_dsn: str = "host=localhost port=5432 dbname=kaizen user=kaizen_etl"
    etl_db_password: SecretStr
    mongo_url: str = "mongodb://127.0.0.1:27017/"
    mongo_etl_password: SecretStr
    mongo_base: str = "kaizen_analitica"
    ca: str | None = None
    analitica_hmac_key: SecretStr
    etl_salidas: Path = Path("/var/lib/kaizen-etl")

    # Los datos del clúster vienen del generador de sintéticos: los indicadores lo dicen.
    datos_sinteticos: bool = True

    # Solo para pruebas: fija "hoy" (en producción es la fecha UTC de la corrida).
    etl_hoy: date | None = None

    # Cada cuánto corre (lo informa el panel; quien lo decide es el temporizador de systemd).
    etl_cada_horas: int = 3

    def hoy(self) -> date:
        return self.etl_hoy or datetime.now(UTC).date()
