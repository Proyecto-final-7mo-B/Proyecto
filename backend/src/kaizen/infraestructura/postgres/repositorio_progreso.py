"""Datos de GET /progreso desde PostgreSQL (implementa aplicacion.puertos.RepositorioProgreso).

Solo lee: los hábitos activos del usuario (con su racha máxima y la meta del nivel 1), sus
check-ins del rango y el rango de la OMS. La RLS deja ver solo lo del usuario de la transacción.
"""

from datetime import date

from psycopg.rows import dict_row

from kaizen.aplicacion.puertos import UsuarioActual
from kaizen.dominio.reglas.progreso import (
    DatosProgreso,
    HabitoProgreso,
    ReferenciaOms,
    RegistroProgreso,
)
from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo

# fecha_creacion::date usa la zona de la transacción (la del usuario): es su día local
SQL_HABITOS = """
SELECT h.id, h.nombre, c.nombre AS categoria, c.clave AS categoria_clave,
       s.clave AS subcategoria_clave, h.frecuencia_tipo, h.dias_semana, h.veces_semana,
       h.fecha_creacion::date AS creado, h.meta,
       (SELECT n.meta_valor FROM nivel_habito n
         WHERE n.region = h.region AND n.habito_id = h.id
         ORDER BY n.nivel LIMIT 1) AS meta_inicial,
       coalesce(r.racha_maxima, 0) AS racha_maxima, u.factor_a_base
  FROM habito h
  JOIN categoria c ON c.id = h.categoria_id
  JOIN subcategoria s ON s.id = h.subcategoria_id
  LEFT JOIN v_racha_vigente r ON r.region = h.region AND r.habito_id = h.id
  LEFT JOIN unidad_subcategoria u ON u.subcategoria_id = h.subcategoria_id AND u.unidad = h.unidad
 WHERE h.region = %s AND h.usuario_id = %s AND h.activo
"""

SQL_REGISTROS = """
SELECT habito_id, fecha, cumplido, valor
  FROM registro
 WHERE region = %s AND usuario_id = %s AND fecha BETWEEN %s AND %s
"""

SQL_OMS = """
SELECT r.optimo_desde, r.optimo_hasta, r.cita
  FROM referencia_cientifica r
  JOIN subcategoria s ON s.id = r.subcategoria_id
 WHERE s.clave = 'aerobico_moderado'
"""


def _numero(valor: object) -> float | None:
    return None if valor is None else float(valor)  # type: ignore[arg-type]


class RepositorioProgresoPg:
    def __init__(self, uow: UnidadDeTrabajo) -> None:
        self._uow = uow

    def datos(self, usuario: UsuarioActual, zona: str, desde: date, hasta: date) -> DatosProgreso:
        with self._uow.transaccion(usuario.id, zona) as conn:
            cur = conn.cursor(row_factory=dict_row)
            habitos = cur.execute(SQL_HABITOS, (usuario.region, usuario.id)).fetchall()
            registros = cur.execute(
                SQL_REGISTROS, (usuario.region, usuario.id, desde, hasta)
            ).fetchall()
            oms = cur.execute(SQL_OMS).fetchone()
        return DatosProgreso(
            habitos=[
                HabitoProgreso(
                    id=h["id"],
                    nombre=h["nombre"],
                    categoria=h["categoria"],
                    categoria_clave=h["categoria_clave"],
                    subcategoria_clave=h["subcategoria_clave"],
                    frecuencia_tipo=h["frecuencia_tipo"],
                    dias_semana=h["dias_semana"],
                    veces_semana=h["veces_semana"],
                    creado=h["creado"],
                    meta=float(h["meta"]),
                    meta_inicial=float(h["meta_inicial"] or h["meta"]),
                    racha_maxima=h["racha_maxima"],
                    factor_a_base=_numero(h["factor_a_base"]),
                )
                for h in habitos
            ],
            registros=[
                RegistroProgreso(r["habito_id"], r["fecha"], r["cumplido"], _numero(r["valor"]))
                for r in registros
            ],
            oms=ReferenciaOms(float(oms["optimo_desde"]), float(oms["optimo_hasta"]), oms["cita"])
            if oms
            else None,
        )
