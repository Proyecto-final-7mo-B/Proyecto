"""Lee el estado del clúster de la API REST de Patroni (implementa puertos.FuenteCluster).

- mTLS: Patroni solo responde a quien presente el certificado de cliente `kaizen-api-patroni`
  firmado por la CA interna. La verificación del servidor (CA + IP en el SAN) nunca se apaga.
- Solo `GET /cluster`. Nada que cambie algo (switchover, failover, restart, PATCH /config).
- Se pregunta a los nodos en orden; si uno no responde en 2 s, al siguiente. Cualquier nodo da
  la vista completa del clúster. Si ninguno responde: None (la API responde 503).
- Biblioteca estándar (ssl, http.client): bloqueante, se llama desde una ruta `def`.
"""

import http.client
import json
import logging
import ssl
from urllib.parse import urlsplit

from kaizen.aplicacion.puertos import Objeto

log = logging.getLogger("kaizen.patroni")
ESPERA_S = 2.0


class FuenteClusterPatroni:
    def __init__(
        self, urls: list[str], ca: str, cert: str, key: str, espera: float = ESPERA_S
    ) -> None:
        self._urls = urls
        self._ca = ca
        self._cert = cert
        self._key = key
        self._espera = espera
        self._ctx: ssl.SSLContext | None = None

    def _contexto(self) -> ssl.SSLContext:
        """Se arma en la primera consulta: si faltan los archivos, la API arranca igual."""
        if self._ctx is None:
            ctx = ssl.create_default_context(cafile=self._ca)  # verifica a Patroni
            ctx.minimum_version = ssl.TLSVersion.TLSv1_3
            ctx.load_cert_chain(certfile=self._cert, keyfile=self._key)  # el nuestro, de cliente
            self._ctx = ctx
        return self._ctx

    def estado(self) -> Objeto | None:
        try:
            ctx = self._contexto()
        except (OSError, ssl.SSLError) as e:
            log.error("No se pudo cargar el certificado de Patroni: %s", e)
            return None
        for url in self._urls:
            partes = urlsplit(url)
            if partes.scheme != "https" or not partes.hostname:
                log.error("URL de Patroni no válida: %s", url)
                continue
            conexion = http.client.HTTPSConnection(
                partes.hostname, partes.port or 8008, context=ctx, timeout=self._espera
            )
            try:
                conexion.request("GET", "/cluster")
                respuesta = conexion.getresponse()
                if respuesta.status == 200:
                    datos = json.loads(respuesta.read())
                    if isinstance(datos, dict):
                        return datos
                log.warning("Patroni %s respondió %s", partes.hostname, respuesta.status)
            except (OSError, ssl.SSLError, ValueError, http.client.HTTPException) as e:
                log.warning("Patroni %s no responde: %s", partes.hostname, e)
            finally:
                conexion.close()
        return None


class ClusterApagado:
    """Sin KAIZEN_PATRONI_URLS (en local): /admin/cluster responde 503."""

    def estado(self) -> Objeto | None:
        return None


def separar_urls(texto: str) -> list[str]:
    """ "https://a:8008, https://b:8008" -> ["https://a:8008", "https://b:8008"]."""
    return [u.strip() for u in texto.split(",") if u.strip()]
