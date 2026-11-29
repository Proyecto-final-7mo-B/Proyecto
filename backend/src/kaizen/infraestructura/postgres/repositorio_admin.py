"""Administración sobre PostgreSQL (implementa aplicacion.puertos.RepositorioAdmin).

- `v_usuario_admin` ya trae el nombre y el correo enmascarados; la API nunca lee los reales.
- `v_metricas_region` solo trae grupos de 5 usuarios o más (k-anonimato).
- Suspender o reactivar es `CALL sp_admin_suspender_usuario`, que vuelve a revisar que quien
  llama sea admin activo (KZ010), cierra las sesiones del suspendido y deja la bitácora.
"""

from typing import Any
from uuid import UUID

from psycopg.rows import dict_row

from kaizen.aplicacion.puertos import FiltroUsuarios, Objeto, UsuarioActual
from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo
from kaizen.infraestructura.postgres.repositorio_habitos import numero

# Sin f-strings: cada consulta es un texto fijo y todos los valores van como parámetros
SQL_USUARIOS = """
SELECT id, region, pais, rol, fecha_registro, nombre_mascara, email_mascara,
       coalesce(bloqueado, false) AS bloqueado, consiente_senales, suspendido, suspendido_en,
       suspension_motivo, count(*) OVER () AS total
  FROM v_usuario_admin
 WHERE (%(region)s::text IS NULL OR region = %(region)s::text)
   AND (%(rol)s::text IS NULL OR rol = %(rol)s::text)
   AND (%(suspendido)s::boolean IS NULL OR suspendido = %(suspendido)s::boolean)
   AND (%(email_hmac)s::text IS NULL OR id = (SELECT usuario_id FROM directorio_usuarios
                                              WHERE email_hmac = %(email_hmac)s::text))
 ORDER BY fecha_registro DESC, id
 LIMIT %(limite)s OFFSET %(desde)s
"""
SQL_USUARIO = """
SELECT id, region, pais, rol, fecha_registro, nombre_mascara, email_mascara,
       coalesce(bloqueado, false) AS bloqueado, consiente_senales, suspendido, suspendido_en,
       suspension_motivo
  FROM v_usuario_admin
 WHERE id = %s
"""
SQL_SUSPENDER = "CALL sp_admin_suspender_usuario(%s, %s, %s, %s, %s::inet)"
SQL_METRICAS = """
SELECT region, categoria, usuarios, habitos, racha_promedio
  FROM v_metricas_region
 ORDER BY region, categoria
"""
SQL_CATEGORIAS_ACTIVAS = "SELECT count(*) FROM categoria WHERE activa"


class RepositorioAdminPg:
    def __init__(self, uow: UnidadDeTrabajo) -> None:
        self._uow = uow

    def usuarios(self, admin: UsuarioActual, filtro: FiltroUsuarios) -> tuple[list[Objeto], int]:
        params: dict[str, Any] = {
            "region": filtro.region,
            "rol": filtro.rol,
            "suspendido": filtro.suspendido,
            "email_hmac": filtro.email_hmac,
            "limite": filtro.por_pagina,
            "desde": (filtro.pagina - 1) * filtro.por_pagina,
        }
        with self._uow.transaccion(admin.id) as conn:
            filas = conn.cursor(row_factory=dict_row).execute(SQL_USUARIOS, params).fetchall()
            if not filas and filtro.pagina > 1:  # página después de la última: falta el total
                params |= {"limite": 1, "desde": 0}
                primera = conn.cursor(row_factory=dict_row).execute(SQL_USUARIOS, params)
                total = next((int(f["total"]) for f in primera.fetchall()), 0)
                return [], total
        total = int(filas[0]["total"]) if filas else 0
        return [{k: v for k, v in f.items() if k != "total"} for f in filas], total

    def usuario(self, admin: UsuarioActual, usuario_id: UUID) -> Objeto | None:
        with self._uow.transaccion(admin.id) as conn:
            fila: Objeto | None = (
                conn.cursor(row_factory=dict_row).execute(SQL_USUARIO, (usuario_id,)).fetchone()
            )
        return fila

    def suspender(
        self,
        admin: UsuarioActual,
        usuario_id: UUID,
        suspender: bool,
        motivo: str | None,
        ip: str | None,
    ) -> None:
        with self._uow.transaccion(admin.id) as conn:
            conn.execute(SQL_SUSPENDER, (admin.id, usuario_id, suspender, motivo, ip))

    def metricas_region(self, admin: UsuarioActual) -> list[Objeto]:
        with self._uow.transaccion(admin.id) as conn:
            filas = conn.cursor(row_factory=dict_row).execute(SQL_METRICAS).fetchall()
        return [f | {"racha_promedio": numero(f["racha_promedio"])} for f in filas]

    def categorias_activas(self, admin: UsuarioActual) -> int:
        with self._uow.transaccion(admin.id) as conn:
            fila = conn.execute(SQL_CATEGORIAS_ACTIVAS).fetchone()
        return int(fila[0]) if fila else 0
