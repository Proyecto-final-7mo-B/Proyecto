"""Casos de uso de las cápsulas del tiempo (F3, contrato v1.9, §6.9).

Una cápsula es un mensaje para "tu yo del futuro" que se abre al llegar a una racha (7, 30 o 66
días). La API cifra el mensaje con AES-256-GCM antes de guardarlo: en la base solo hay bytes
cifrados y ni el DBA puede leerlos. La base decide si ya se puede abrir (trigger T7, con la
racha con protector) y otorga el logro `capsula_abierta`.
"""

from uuid import UUID, uuid4

from kaizen.aplicacion.puertos import (
    Cifrador,
    NuevaCapsula,
    Objeto,
    RepositorioCapsulas,
    UsuarioActual,
)

OBJETIVOS = (7, 30, 66)  # días; el 21 no tiene sustento científico (contrato v1.6)


class ServicioCapsulas:
    def __init__(self, repo: RepositorioCapsulas, cifrador: Cifrador) -> None:
        self._repo = repo
        self._cifrador = cifrador

    def crear(
        self,
        usuario: UsuarioActual,
        zona: str,
        habito_id: UUID,
        mensaje: str,
        racha_objetivo: int,
        tiene_foto: bool,
    ) -> Objeto:
        """Sella la cápsula. El id se crea aquí porque el cifrado lo usa como AAD."""
        capsula_id = uuid4()
        nueva = NuevaCapsula(
            id=capsula_id,
            habito_id=habito_id,
            mensaje_cifrado=self._cifrador.cifrar(mensaje, capsula_id),
            llave_version=self._cifrador.version,
            racha_objetivo=racha_objetivo,
            tiene_foto=tiene_foto,
        )
        return self._repo.crear(usuario, zona, nueva)

    def listar(self, usuario: UsuarioActual, zona: str, estado: str | None) -> list[Objeto]:
        """Las cápsulas del usuario, sin el mensaje."""
        return self._repo.listar(usuario, zona, estado)

    def abrir(self, usuario: UsuarioActual, zona: str, capsula_id: UUID) -> Objeto:
        """Abre la cápsula si la racha ya llegó; si ya estaba abierta, da otra vez el mensaje."""
        abierta = self._repo.abrir(usuario, zona, capsula_id)
        if abierta.llave_version != self._cifrador.version:  # pragma: no cover - aún no rotamos
            raise RuntimeError(f"No hay llave de cápsulas versión {abierta.llave_version}")
        return {
            "id": capsula_id,
            "mensaje": self._cifrador.descifrar(abierta.mensaje_cifrado, capsula_id),
            "abierta_en": abierta.abierta_en,
        }
