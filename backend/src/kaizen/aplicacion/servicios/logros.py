"""Caso de uso de GET /logros (contrato v1.9, §6.13).

Los logros los otorga la base (triggers al subir la racha, al aceptar una subida de la Escalera,
al abrir una cápsula y al escribir la primera intención; la tarea semanal da `semana_oms` y
`ritmo_ideal`). La API solo los lee; la app detecta los nuevos comparando con su copia local.
"""

from kaizen.aplicacion.puertos import Objeto, RepositorioLogros, UsuarioActual


class ServicioLogros:
    def __init__(self, repo: RepositorioLogros) -> None:
        self._repo = repo

    def logros(self, usuario: UsuarioActual, zona: str) -> list[Objeto]:
        return self._repo.logros(usuario, zona)
