"""La cuenta del usuario sobre PostgreSQL (implementa aplicacion.puertos.RepositorioCuenta).

- La RLS de `usuario` solo deja ver y cambiar la fila del usuario de la transacción.
- kaizen_api solo puede cambiar algunas columnas de `usuario` (nombre, contraseña, intentos,
  consentimiento): el correo, el país y la región no se tocan (contrato §6.2).
- Retirar el consentimiento y borrar la cuenta son procedimientos de la base; los dos dejan su
  evento en la bitácora (que no se borra con la cuenta).
- Cada cambio deja su renglón en la bitácora de auditoría.
"""

from datetime import datetime
from typing import Any

from psycopg import Connection
from psycopg.rows import dict_row

from kaizen.aplicacion.puertos import Credenciales, Objeto, UsuarioActual
from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo
from kaizen.infraestructura.postgres.repositorio_auth import SQL_AUDITAR
from kaizen.infraestructura.postgres.repositorio_habitos import numero

SQL_CUENTA = """
SELECT id, nombre, email, pais, region, rol, fecha_registro,
       consentimiento_senales_en IS NOT NULL AS consentimiento_senales, consentimiento_senales_en
  FROM usuario
 WHERE region = %s AND id = %s
"""
SQL_NOMBRE = "UPDATE usuario SET nombre = %s WHERE region = %s AND id = %s"
SQL_CREDENCIALES = """
SELECT email, password_hash, intentos_fallidos, bloqueado_hasta
  FROM usuario
 WHERE region = %s AND id = %s
"""
SQL_FALLO = (
    "UPDATE usuario SET intentos_fallidos = %s, bloqueado_hasta = %s WHERE region = %s AND id = %s"
)
SQL_CONTRASENA = """
UPDATE usuario SET password_hash = %s, intentos_fallidos = 0, bloqueado_hasta = NULL
 WHERE region = %s AND id = %s
"""
# Cierra las sesiones de las DEMÁS familias. Sin `sid` en el token se cierran todas
# (IS DISTINCT FROM con NULL es verdadero): es lo más seguro.
SQL_REVOCAR_OTRAS = """
UPDATE sesion SET revocada_en = now()
 WHERE region = %(region)s AND usuario_id = %(usuario)s AND revocada_en IS NULL
   AND familia IS DISTINCT FROM (SELECT familia FROM sesion
                                  WHERE region = %(region)s AND jti = %(sid)s::uuid)
"""
SQL_CONSENTIR = """
UPDATE usuario SET consentimiento_senales_en = coalesce(consentimiento_senales_en, now())
 WHERE region = %s AND id = %s
"""
SQL_RETIRAR = "CALL sp_retirar_consentimiento_senales(%s, %s, NULL)"
SQL_ELIMINAR = "CALL sp_eliminar_cuenta(%s, %s, %s::inet)"

# ---- Exportación (GET /cuenta/datos): todo lo del usuario, con la RLS puesta
SQL_HABITOS = """
SELECT h.id, h.nombre, c.nombre AS categoria, s.nombre AS subcategoria, h.frecuencia_tipo,
       h.dias_semana, h.veces_semana, h.meta, h.unidad, h.prioridad, h.intencion, h.activo,
       h.escalera_activa, h.fecha_creacion
  FROM habito h
  LEFT JOIN categoria c ON c.id = h.categoria_id
  LEFT JOIN subcategoria s ON s.id = h.subcategoria_id
 WHERE h.region = %(region)s AND h.usuario_id = %(usuario)s
 ORDER BY h.fecha_creacion
"""
SQL_REGISTROS = """
SELECT id, habito_id, fecha, cumplido, valor, origen, registrado_en
  FROM registro
 WHERE region = %(region)s AND usuario_id = %(usuario)s
 ORDER BY fecha, registrado_en
"""
SQL_NIVELES = """
SELECT n.habito_id, n.nivel, n.meta_valor AS meta, n.vigente_desde, n.vigente_hasta
  FROM nivel_habito n
  JOIN habito h ON h.region = n.region AND h.id = n.habito_id
 WHERE n.region = %(region)s AND h.usuario_id = %(usuario)s
 ORDER BY n.habito_id, n.vigente_desde, n.nivel
"""
SQL_SUGERENCIAS = """
SELECT s.id, s.habito_id, s.tipo, s.motivo, s.meta_actual, s.meta_propuesta,
       s.cumplimiento_14d, s.estado, s.creada_en, s.resuelta_en
  FROM sugerencia_ajuste s
  JOIN habito h ON h.region = s.region AND h.id = s.habito_id
 WHERE s.region = %(region)s AND h.usuario_id = %(usuario)s
 ORDER BY s.creada_en
"""
SQL_SENALES = """
SELECT fecha, animo, energia FROM senal_diaria
 WHERE region = %(region)s AND usuario_id = %(usuario)s
 ORDER BY fecha
"""
SQL_CAPSULAS = """
SELECT id, habito_id, racha_objetivo, estado, tiene_foto, creada_en, abierta_en
  FROM capsula
 WHERE region = %(region)s AND usuario_id = %(usuario)s
 ORDER BY creada_en
"""
SQL_LOGROS = """
SELECT logro_clave AS clave, habito_id, obtenido_en
  FROM logro_usuario
 WHERE region = %(region)s AND usuario_id = %(usuario)s
 ORDER BY obtenido_en
"""
SQL_ABRIR = "CALL sp_abrir_capsula(%s, %s, %s, NULL, NULL)"

DECIMALES = ("meta", "valor", "meta_actual", "meta_propuesta", "cumplimiento_14d")


def _numeros(fila: dict[str, Any]) -> Objeto:
    """Los numeric de PostgreSQL llegan como Decimal: en el JSON van como número."""
    return {k: numero(v) if k in DECIMALES and v is not None else v for k, v in fila.items()}


def _auditar(
    conn: Connection, usuario: UsuarioActual, accion: str, resultado: str, ip: str | None
) -> None:
    conn.execute(SQL_AUDITAR, (usuario.id, usuario.region, accion, resultado, ip))


class RepositorioCuentaPg:
    def __init__(self, uow: UnidadDeTrabajo) -> None:
        self._uow = uow

    def cuenta(self, usuario: UsuarioActual, zona: str) -> Objeto | None:
        with self._uow.transaccion(usuario.id, zona) as conn:
            cur = conn.cursor(row_factory=dict_row)
            fila: Objeto | None = cur.execute(SQL_CUENTA, (usuario.region, usuario.id)).fetchone()
        return fila

    def cambiar_nombre(self, usuario: UsuarioActual, zona: str, nombre: str) -> None:
        with self._uow.transaccion(usuario.id, zona) as conn:
            conn.execute(SQL_NOMBRE, (nombre, usuario.region, usuario.id))
            _auditar(conn, usuario, "usuario.rectificacion", "exito", None)

    def credenciales(self, usuario: UsuarioActual) -> Credenciales | None:
        with self._uow.transaccion(usuario.id) as conn:
            fila = conn.execute(SQL_CREDENCIALES, (usuario.region, usuario.id)).fetchone()
        return None if fila is None else Credenciales(*fila)

    def registrar_fallo(
        self,
        usuario: UsuarioActual,
        intentos: int,
        bloqueado_hasta: datetime | None,
        accion: str,
        ip: str | None,
    ) -> None:
        with self._uow.transaccion(usuario.id) as conn:
            conn.execute(SQL_FALLO, (intentos, bloqueado_hasta, usuario.region, usuario.id))
            _auditar(conn, usuario, accion, "fallo", ip)

    def cambiar_contrasena(self, usuario: UsuarioActual, password_hash: str, ip: str | None) -> int:
        params = {"region": usuario.region, "usuario": usuario.id, "sid": usuario.sesion}
        with self._uow.transaccion(usuario.id) as conn:
            conn.execute(SQL_CONTRASENA, (password_hash, usuario.region, usuario.id))
            revocadas = conn.execute(SQL_REVOCAR_OTRAS, params).rowcount
            _auditar(conn, usuario, "usuario.cambio_contrasena", "exito", ip)
        return revocadas

    def consentir_senales(self, usuario: UsuarioActual, zona: str) -> None:
        with self._uow.transaccion(usuario.id, zona) as conn:
            conn.execute(SQL_CONSENTIR, (usuario.region, usuario.id))
            _auditar(conn, usuario, "usuario.consentimiento_senales", "exito", None)

    def retirar_senales(self, usuario: UsuarioActual, zona: str) -> int:
        with self._uow.transaccion(usuario.id, zona) as conn:
            fila = conn.execute(SQL_RETIRAR, (usuario.region, usuario.id)).fetchone()
        return int(fila[0]) if fila else 0

    def exportar(self, usuario: UsuarioActual, zona: str) -> Objeto:
        params = {"region": usuario.region, "usuario": usuario.id}
        with self._uow.transaccion(usuario.id, zona) as conn:
            cur = conn.cursor(row_factory=dict_row)
            datos: dict[str, Any] = {
                "cuenta": cur.execute(SQL_CUENTA, (usuario.region, usuario.id)).fetchone()
            }
            for clave, sql in (
                ("habitos", SQL_HABITOS),
                ("registros", SQL_REGISTROS),
                ("niveles", SQL_NIVELES),
                ("sugerencias", SQL_SUGERENCIAS),
                ("senales", SQL_SENALES),
                ("capsulas", SQL_CAPSULAS),
                ("logros", SQL_LOGROS),
            ):
                datos[clave] = [_numeros(f) for f in cur.execute(sql, params).fetchall()]
            # kaizen_api no lee mensaje_cifrado: el de las abiertas lo da sp_abrir_capsula
            for c in datos["capsulas"]:
                if c["estado"] == "abierta":
                    fila = conn.execute(SQL_ABRIR, (usuario.region, usuario.id, c["id"])).fetchone()
                    c["mensaje_cifrado"] = bytes(fila[0]) if fila else None
        return datos

    def eliminar(self, usuario: UsuarioActual, ip: str | None) -> None:
        with self._uow.transaccion(usuario.id) as conn:
            conn.execute(SQL_ELIMINAR, (usuario.region, usuario.id, ip))
