"""Escalera Kaizen sobre PostgreSQL (implementa aplicacion.puertos.RepositorioEscalera).

- Las sugerencias las escribe la tarea diaria; aquí solo se leen y se responden con
  `CALL sp_responder_sugerencia`, que revisa que la sugerencia sea del usuario (KZ004) y siga
  pendiente (KZ005), abre el nivel nuevo y deja la respuesta en la bitácora.
- La RLS solo deja ver los hábitos y sugerencias del usuario de la transacción.
"""

from typing import Any
from uuid import UUID

from psycopg import Error
from psycopg.rows import dict_row

from kaizen.aplicacion.puertos import Objeto, UsuarioActual
from kaizen.dominio.excepciones import SugerenciaResuelta
from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo
from kaizen.infraestructura.postgres.repositorio_habitos import evaluacion, numero

SQL_PENDIENTES = """
SELECT s.id, s.habito_id, h.nombre AS habito_nombre, s.tipo, s.motivo, s.meta_actual,
       s.meta_propuesta, s.cumplimiento_14d, r.cita, s.estado, s.creada_en, s.resuelta_en
  FROM sugerencia_ajuste s
  JOIN habito h ON h.region = s.region AND h.id = s.habito_id
  LEFT JOIN referencia_cientifica r ON r.id = s.referencia_id
 WHERE s.region = %s AND h.usuario_id = %s AND h.activo AND s.estado = 'pendiente'
 ORDER BY s.creada_en DESC, h.nombre
"""

SQL_RESPONDER = "CALL sp_responder_sugerencia(%s, %s, %s, %s)"

SQL_NIVEL_NUEVO = """
SELECT n.nivel, n.meta_valor
  FROM sugerencia_ajuste s
  JOIN nivel_habito n
    ON n.region = s.region AND n.habito_id = s.habito_id AND n.vigente_hasta IS NULL
 WHERE s.region = %s AND s.id = %s
"""

SQL_HABITO = """
SELECT h.id, h.escalera_activa, h.unidad, h.meta, n.nivel,
       e.zona, e.sentido, e.volumen, e.unidad_base, e.periodo, e.optimo_desde, e.optimo_hasta,
       e.maximo, e.meta_sugerida, e.paso, e.cita, e.fuentes, e.url, e.confianza, e.nota
  FROM habito h
  LEFT JOIN nivel_habito n
         ON n.region = h.region AND n.habito_id = h.id AND n.vigente_hasta IS NULL
  LEFT JOIN v_habito_evidencia e ON e.region = h.region AND e.habito_id = h.id
 WHERE h.region = %s AND h.id = %s
"""

SQL_NIVELES = """
SELECT nivel, meta_valor, vigente_desde, vigente_hasta
  FROM nivel_habito
 WHERE region = %s AND habito_id = %s
 ORDER BY vigente_desde, nivel
"""

# resuelta_en::date usa la zona de la transacción: es el día local del usuario
SQL_SUGERENCIAS_HABITO = """
SELECT id, tipo, motivo, meta_actual, meta_propuesta, cumplimiento_14d, estado,
       resuelta_en::date AS fecha
  FROM sugerencia_ajuste
 WHERE region = %s AND habito_id = %s
 ORDER BY creada_en DESC
"""


def sugerencia(fila: dict[str, Any]) -> Objeto:
    return fila | {
        "meta_actual": numero(fila["meta_actual"]),
        "meta_propuesta": numero(fila["meta_propuesta"]),
        "cumplimiento_14d": numero(fila["cumplimiento_14d"]),
    }


class RepositorioEscaleraPg:
    def __init__(self, uow: UnidadDeTrabajo) -> None:
        self._uow = uow

    def sugerencias(self, usuario: UsuarioActual, zona: str) -> list[Objeto]:
        with self._uow.transaccion(usuario.id, zona) as conn:
            cur = conn.cursor(row_factory=dict_row)
            filas = cur.execute(SQL_PENDIENTES, (usuario.region, usuario.id)).fetchall()
        return [sugerencia(f) for f in filas]

    def responder(
        self, usuario: UsuarioActual, zona: str, sugerencia_id: UUID, aceptar: bool
    ) -> Objeto:
        try:
            with self._uow.transaccion(usuario.id, zona) as conn:
                conn.execute(SQL_RESPONDER, (usuario.region, usuario.id, sugerencia_id, aceptar))
                nivel = None
                if aceptar:
                    nivel = conn.execute(
                        SQL_NIVEL_NUEVO, (usuario.region, sugerencia_id)
                    ).fetchone()
        except Error as error:
            if error.sqlstate == "KZ005":  # en la Escalera, KZ005 = ya se había resuelto
                raise SugerenciaResuelta("Esa sugerencia ya se resolvió") from error
            raise
        if nivel is None:
            return {"estado": "rechazada", "nivel": None, "meta_nueva": None}
        return {"estado": "aceptada", "nivel": nivel[0], "meta_nueva": numero(nivel[1])}

    def escalera(self, usuario: UsuarioActual, zona: str, habito_id: UUID) -> Objeto | None:
        clave = (usuario.region, habito_id)
        with self._uow.transaccion(usuario.id, zona) as conn:
            cur = conn.cursor(row_factory=dict_row)
            h = cur.execute(SQL_HABITO, clave).fetchone()
            if h is None:  # no existe o la RLS lo esconde (es de otro usuario)
                return None
            niveles = cur.execute(SQL_NIVELES, clave).fetchall()
            sugerencias = cur.execute(SQL_SUGERENCIAS_HABITO, clave).fetchall()
        pendiente = next((s for s in sugerencias if s["estado"] == "pendiente"), None)
        return {
            "habito_id": h["id"],
            "escalera_activa": h["escalera_activa"],
            "nivel_actual": h["nivel"],
            "meta_actual": numero(h["meta"]),
            "unidad": h["unidad"],
            "niveles": [
                {
                    "nivel": n["nivel"],
                    "meta": numero(n["meta_valor"]),
                    "desde": n["vigente_desde"],
                    "hasta": n["vigente_hasta"],
                }
                for n in niveles
            ],
            "sugerencia_pendiente": None
            if pendiente is None
            else {
                "id": pendiente["id"],
                "tipo": pendiente["tipo"],
                "motivo": pendiente["motivo"],
                "meta_propuesta": numero(pendiente["meta_propuesta"]),
                "cumplimiento_14d": numero(pendiente["cumplimiento_14d"]),
            },
            "evaluacion": evaluacion(h),
            "historial": [
                {
                    "fecha": s["fecha"],
                    "tipo": s["tipo"],
                    "motivo": s["motivo"],
                    "de": numero(s["meta_actual"]),
                    "a": numero(s["meta_propuesta"]),
                    "estado": s["estado"],
                }
                for s in sugerencias
                if s["estado"] != "pendiente"
            ],
        }
