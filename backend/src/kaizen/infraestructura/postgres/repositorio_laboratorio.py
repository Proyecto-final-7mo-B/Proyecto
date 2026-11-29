"""Hábitos activos del usuario para el Laboratorio (implementa puertos.RepositorioLaboratorio).

Con los mismos nombres de categoría y subcategoría que usa el ETL, para poder relacionarlos con
cada perspectiva. La RLS deja ver solo los hábitos del usuario de la transacción.
"""

from psycopg.rows import dict_row

from kaizen.aplicacion.puertos import UsuarioActual
from kaizen.dominio.reglas.laboratorio import HabitoLaboratorio
from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo

SQL_HABITOS = """
SELECT h.id, h.nombre, c.nombre AS categoria, s.nombre AS subcategoria,
       s.clave AS subcategoria_clave
  FROM habito h
  JOIN categoria c ON c.id = h.categoria_id
  JOIN subcategoria s ON s.id = h.subcategoria_id
 WHERE h.region = %s AND h.usuario_id = %s AND h.activo
 ORDER BY h.nombre, h.id
"""


class RepositorioLaboratorioPg:
    def __init__(self, uow: UnidadDeTrabajo) -> None:
        self._uow = uow

    def habitos_activos(self, usuario: UsuarioActual, zona: str) -> list[HabitoLaboratorio]:
        with self._uow.transaccion(usuario.id, zona) as conn:
            cur = conn.cursor(row_factory=dict_row)
            filas = cur.execute(SQL_HABITOS, (usuario.region, usuario.id)).fetchall()
        return [HabitoLaboratorio(**fila) for fila in filas]
