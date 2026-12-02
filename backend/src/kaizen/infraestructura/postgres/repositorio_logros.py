"""Logros sobre PostgreSQL (implementa aplicacion.puertos.RepositorioLogros).

`fn_logros_usuario` arma el catálogo con lo obtenido y el progreso (respeta la RLS de
`logro_usuario`). Aquí solo se agrega el nombre del hábito con el que se obtuvo cada logro.
"""

from typing import Any

from psycopg.rows import dict_row

from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo

# WITH ORDINALITY conserva el orden del catálogo que da la función (logro.orden)
SQL_LOGROS = """
SELECT f.clave, f.nombre, f.descripcion, f.icono, f.tipo, f.objetivo, f.progreso, f.obtenido,
       f.obtenido_en, f.habito_id, h.nombre AS habito_nombre, f.porque, f.fuentes
  FROM fn_logros_usuario(%(region)s, %(usuario)s) WITH ORDINALITY AS f
  LEFT JOIN habito h ON h.region = %(region)s AND h.id = f.habito_id
 ORDER BY f.ordinality
"""


def logro(fila: dict[str, Any]) -> Objeto:
    """`habito` es null si el logro no es de un hábito o si ese hábito ya se eliminó: los logros
    ganados se quedan (contrato v1.9, §6.4), pero el hábito ya no existe para mostrar su nombre."""
    habito_id = fila.pop("habito_id")
    nombre = fila.pop("habito_nombre")
    sin_habito = habito_id is None or nombre is None
    return fila | {"habito": None if sin_habito else {"id": habito_id, "nombre": nombre}}


class RepositorioLogrosPg:
    def __init__(self, uow: UnidadDeTrabajo) -> None:
        self._uow = uow

    def logros(self, usuario: UsuarioActual, zona: str) -> list[Objeto]:
        params = {"region": usuario.region, "usuario": usuario.id}
        with self._uow.transaccion(usuario.id, zona) as conn:
            filas = conn.cursor(row_factory=dict_row).execute(SQL_LOGROS, params).fetchall()
        return [logro(f) for f in filas]
