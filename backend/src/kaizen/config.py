"""Configuración leída de variables de entorno (KAIZEN_*) o del archivo .env.

En local, .env es una copia del del entorno de Jael (llaves de DESARROLLO).
En producción las mismas variables vienen de /etc/kaizen/api.env en nodo1.
El .env nunca se sube a Git (.gitignore).
"""

from typing import Literal

from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict

CONNINFO_LOCAL = (
    "host=localhost port=5432 dbname=kaizen user=kaizen_api "
    "application_name=kaizen-api options='-c search_path=kaizen'"
)


class Configuracion(BaseSettings):
    model_config = SettingsConfigDict(
        env_prefix="KAIZEN_", env_file=".env", env_file_encoding="utf-8", extra="ignore"
    )

    db_conninfo: str = CONNINFO_LOCAL  # sin contraseña: va aparte
    db_password: SecretStr
    db_pool_max: int = 10
    email_hmac_key: SecretStr
    capsula_key_v1: SecretStr
    jwt_llave_privada: SecretStr
    jwt_kid: str
    zona_horaria_defecto: str = "America/Mexico_City"
    # Correo de "recuperar contraseña" (en local, Mailpit). Sin servidor, solo no se manda.
    smtp_host: str = "localhost"
    smtp_puerto: int = 1025
    smtp_usuario: str = ""
    smtp_contrasena: SecretStr = SecretStr("")
    smtp_tls: Literal["starttls", "ssl", "ninguno"] = "ninguno"
    smtp_remitente: str = "Kaizen <no-responder@kaizen.test>"
    url_restablecer: str = "http://localhost:8080/restablecer"  # la página que abre el enlace
    # MongoDB del HomeLab (analítica, solo lectura). Si falta la contraseña o la llave,
    # la API arranca igual y /admin/analitica y /laboratorio/perspectivas responden 503.
    mongo_url: str = "mongodb://localhost:27017/"
    mongo_api_password: SecretStr | None = None
    analitica_hmac_key: SecretStr | None = None  # la misma del ETL: si cambia, no se encuentra nada
    # API REST de Patroni (GET /admin/cluster), con certificado de cliente (mTLS). En local no hay
    # Patroni: con patroni_urls vacío, /admin/cluster responde 503 directo.
    patroni_urls: str = ""  # "https://10.10.0.1:8008,https://10.10.0.2:8008,…"
    patroni_ca: str = ""
    patroni_cert: str = ""
    patroni_key: str = ""
