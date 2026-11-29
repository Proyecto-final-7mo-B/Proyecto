"""Señales diarias sobre PostgreSQL (implementa aplicacion.puertos.RepositorioSenales).

- Una señal por usuario y día: (region, usuario_id, fecha) es único, así que guardar otra vez
  el mismo día la reemplaza (ON CONFLICT ... DO UPDATE de animo y energia).
- El trigger T8 rechaza la señal si el usuario no dio su consentimiento (KZ008); la unidad de
  trabajo lo traduce a ConsentimientoRequerido. El dominio escala_1_5 revisa 1 a 5.
- La RLS solo deja leer y escribir las señales del usuario de la transacción.
"""

from datetime import date

from psycopg.rows import dict_row

from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo

SQL_GUARDAR = """
INSERT INTO senal_diaria (region, usuario_id, fecha, animo, energia)
VALUES (%s, %s, %s, %s, %s)
ON CONFLICT (region, usuario_id, fecha)
DO UPDATE SET animo = EXCLUDED.animo, energia = EXCLUDED.energia
RETURNING fecha, animo, energia
"""

SQL_CONSULTAR = """
SELECT fecha, animo, energia
  FROM senal_diaria
 WHERE region = %s AND usuario_id = %s AND fecha BETWEEN %s AND %s
 ORDER BY fecha
"""


class RepositorioSenalesPg:
    def __init__(self, uow: UnidadDeTrabajo) -> None:
        self._uow = uow

    def guardar(
        self, usuario: UsuarioActual, zona: str, fecha: date, animo: int, energia: int
    ) -> Objeto:
        datos = (usuario.region, usuario.id, fecha, animo, energia)
        with self._uow.transaccion(usuario.id, zona) as conn:
            fila = conn.cursor(row_factory=dict_row).execute(SQL_GUARDAR, datos).fetchone()
        if fila is None:  # pragma: no cover - RETURNING siempre devuelve la fila
            raise RuntimeError("La base no devolvió la señal guardada")
        return fila

    def consultar(
        self, usuario: UsuarioActual, zona: str, desde: date, hasta: date
    ) -> list[Objeto]:
        with self._uow.transaccion(usuario.id, zona) as conn:
            cur = conn.cursor(row_factory=dict_row)
            return cur.execute(SQL_CONSULTAR, (usuario.region, usuario.id, desde, hasta)).fetchall()
