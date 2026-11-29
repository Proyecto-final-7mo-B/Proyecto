"""Casos de uso de la Escalera Kaizen (F1, contrato v1.9, §6.6).

Las sugerencias las genera cada día la tarea programada de Jael (`sp_generar_sugerencias`), con
las reglas v2: subir +10 % con constancia alta, bajar −15 % con constancia baja y bajar al máximo
si la meta es excesiva. La API solo las muestra y guarda la respuesta del usuario; la base abre
el nivel nuevo y otorga el logro `primer_micro_paso` al aceptar la primera subida.
"""

from uuid import UUID

from kaizen.aplicacion.puertos import Objeto, RepositorioEscalera, UsuarioActual
from kaizen.dominio.excepciones import NoEncontrado


class ServicioEscalera:
    def __init__(self, repo: RepositorioEscalera) -> None:
        self._repo = repo

    def sugerencias(self, usuario: UsuarioActual, zona: str) -> list[Objeto]:
        """Las sugerencias pendientes del usuario (una por hábito como máximo)."""
        return self._repo.sugerencias(usuario, zona)

    def responder(
        self, usuario: UsuarioActual, zona: str, sugerencia_id: UUID, aceptar: bool
    ) -> Objeto:
        """Aceptar abre un nivel con la meta propuesta; "Mantener" en la app es aceptar=false."""
        return self._repo.responder(usuario, zona, sugerencia_id, aceptar)

    def escalera(self, usuario: UsuarioActual, zona: str, habito_id: UUID) -> Objeto:
        """Niveles, sugerencia pendiente, evaluación científica e historial de un hábito."""
        datos = self._repo.escalera(usuario, zona, habito_id)
        if datos is None:  # no existe o es de otro usuario: la misma respuesta (anti-IDOR)
            raise NoEncontrado("Hábito no encontrado")
        return datos
