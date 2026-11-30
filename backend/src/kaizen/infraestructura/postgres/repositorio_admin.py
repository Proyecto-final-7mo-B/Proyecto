"""Administración sobre PostgreSQL (implementa aplicacion.puertos.RepositorioAdmin).

- El catálogo solo cambia con los procedimientos `sp_admin_*`: revisan que quien llama sea admin
  activo (KZ010), el nombre (KZ011), los duplicados (KZ013) y dejan todo en la bitácora.

- `v_usuario_admin` ya trae el nombre y el correo enmascarados; la API nunca lee los reales.
- `v_metricas_region` solo trae grupos de 5 usuarios o más (k-anonimato).
- Suspender o reactivar es `CALL sp_admin_suspender_usuario`, que vuelve a revisar que quien
  llama sea admin activo (KZ010), cierra las sesiones del suspendido y deja la bitácora.
"""

from typing import Any
from uuid import UUID

from psycopg.rows import dict_row

from kaizen.aplicacion.puertos import FiltroUsuarios, Objeto, UsuarioActual
from kaizen.dominio.excepciones import NoEncontrado
from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo
from kaizen.infraestructura.postgres.repositorio_habitos import arbol, numero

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

# El mismo árbol que GET /categorias, pero con las inactivas y su campo `activa`
SQL_CATALOGO = """
SELECT c.id AS c_id, c.clave AS c_clave, c.nombre AS c_nombre, c.color, c.icono AS c_icono,
       c.activa AS c_activa,
       s.id AS s_id, s.clave AS s_clave, s.nombre AS s_nombre, s.icono AS s_icono, s.sentido,
       s.activa AS s_activa,
       u.unidad, u.factor_a_base, u.paso, u.minimo, u.maximo AS u_maximo,
       r.periodo, r.unidad_base, r.optimo_desde, r.optimo_hasta, r.maximo AS r_maximo,
       r.piso_bajada, r.cita, r.fuentes, r.url, r.confianza, r.nota, r.id AS r_id
  FROM categoria c
  LEFT JOIN subcategoria s ON s.categoria_id = c.id
  LEFT JOIN unidad_subcategoria u ON u.subcategoria_id = s.id
  LEFT JOIN referencia_cientifica r ON r.subcategoria_id = s.id
 WHERE (%(categoria)s::uuid IS NULL OR c.id = %(categoria)s::uuid)
   AND (%(subcategoria)s::uuid IS NULL OR s.id = %(subcategoria)s::uuid)
 ORDER BY c.orden, c.nombre, s.orden, s.nombre, u.orden, u.unidad
"""
SQL_CATEGORIA = "SELECT id, nombre, activa FROM categoria WHERE id = %s"
SQL_EXISTE_SUBCATEGORIA = "SELECT 1 FROM subcategoria WHERE id = %s"
SQL_CREAR_CATEGORIA = "CALL sp_admin_crear_categoria(%s, %s, %s::inet, NULL)"
SQL_EDITAR_CATEGORIA = "CALL sp_admin_actualizar_categoria(%s, %s, %s, %s, %s::inet)"
SQL_CREAR_SUBCATEGORIA = "CALL sp_admin_crear_subcategoria(%s, %s, %s, %s, %s, %s::inet, NULL)"
SQL_EDITAR_SUBCATEGORIA = "CALL sp_admin_actualizar_subcategoria(%s, %s, %s, %s, %s::inet)"
SQL_REFERENCIA = """
CALL sp_admin_guardar_referencia(
    %(admin)s, %(subcategoria)s, %(periodo)s::text, %(unidad_base)s::text,
    %(optimo_desde)s::numeric, %(optimo_hasta)s::numeric, %(maximo)s::numeric, %(cita)s::text,
    %(fuentes)s::text, %(url)s::text, %(confianza)s::text, %(nota)s::text, %(ip)s::inet,
    %(piso_bajada)s::numeric)
"""


def catalogo(filas: list[dict[str, Any]]) -> list[Objeto]:
    """El árbol del contrato §6.3 más `activa` en categorías y subcategorías."""
    con_sub = [f for f in filas if f["s_id"] is not None]
    activas = {f["c_id"]: f["c_activa"] for f in filas} | {
        f["s_id"]: f["s_activa"] for f in con_sub
    }
    por_id = {c["id"]: c for c in arbol(con_sub)}
    salida: list[Objeto] = []
    for f in filas:  # en el orden de la consulta, también las categorías sin subcategorías
        if f["c_id"] in {c["id"] for c in salida}:
            continue
        cat = por_id.get(f["c_id"]) or {
            "id": f["c_id"],
            "clave": f["c_clave"],
            "nombre": f["c_nombre"],
            "color": f["color"],
            "icono": f["c_icono"],
            "subcategorias": [],
        }
        cat["activa"] = activas[cat["id"]]
        for sub in cat["subcategorias"]:
            sub["activa"] = activas[sub["id"]]
        salida.append(cat)
    return salida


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

    # ------------------------------------------------------------- catálogo

    def _arbol(
        self, admin: UsuarioActual, categoria: UUID | None = None, subcategoria: UUID | None = None
    ) -> list[Objeto]:
        params = {"categoria": categoria, "subcategoria": subcategoria}
        with self._uow.transaccion(admin.id) as conn:
            filas = conn.cursor(row_factory=dict_row).execute(SQL_CATALOGO, params).fetchall()
        return catalogo(filas)

    def _subcategoria(self, admin: UsuarioActual, subcategoria_id: UUID) -> Objeto:
        (cat,) = self._arbol(admin, subcategoria=subcategoria_id)
        sub: Objeto = cat["subcategorias"][0]
        return sub

    def _categoria(self, admin: UsuarioActual, categoria_id: UUID) -> Objeto:
        with self._uow.transaccion(admin.id) as conn:
            fila: Objeto | None = (
                conn.cursor(row_factory=dict_row).execute(SQL_CATEGORIA, (categoria_id,)).fetchone()
            )
        if fila is None:  # pragma: no cover - el procedimiento ya revisó que existe
            raise NoEncontrado("Categoría no encontrada")
        return fila

    def catalogo(self, admin: UsuarioActual) -> list[Objeto]:
        return self._arbol(admin)

    def crear_categoria(self, admin: UsuarioActual, nombre: str, ip: str | None) -> Objeto:
        with self._uow.transaccion(admin.id) as conn:
            fila = conn.execute(SQL_CREAR_CATEGORIA, (admin.id, nombre, ip)).fetchone()
        if fila is None:  # pragma: no cover - el CALL siempre regresa el id
            raise RuntimeError("La base no devolvió el id de la categoría")
        return self._categoria(admin, fila[0])

    def actualizar_categoria(
        self,
        admin: UsuarioActual,
        categoria_id: UUID,
        nombre: str | None,
        activa: bool | None,
        ip: str | None,
    ) -> Objeto:
        with self._uow.transaccion(admin.id) as conn:
            conn.execute(SQL_EDITAR_CATEGORIA, (admin.id, categoria_id, nombre, activa, ip))
        return self._categoria(admin, categoria_id)

    def crear_subcategoria(
        self,
        admin: UsuarioActual,
        categoria_id: UUID,
        nombre: str,
        sentido: str,
        unidades: list[str],
        ip: str | None,
    ) -> Objeto:
        datos = (admin.id, categoria_id, nombre, sentido, unidades, ip)
        with self._uow.transaccion(admin.id) as conn:
            fila = conn.execute(SQL_CREAR_SUBCATEGORIA, datos).fetchone()
        if fila is None:  # pragma: no cover - el CALL siempre regresa el id
            raise RuntimeError("La base no devolvió el id de la subcategoría")
        return self._subcategoria(admin, fila[0])

    def actualizar_subcategoria(
        self,
        admin: UsuarioActual,
        subcategoria_id: UUID,
        nombre: str | None,
        activa: bool | None,
        ip: str | None,
    ) -> Objeto:
        with self._uow.transaccion(admin.id) as conn:
            conn.execute(SQL_EDITAR_SUBCATEGORIA, (admin.id, subcategoria_id, nombre, activa, ip))
        return self._subcategoria(admin, subcategoria_id)

    def guardar_referencia(
        self, admin: UsuarioActual, subcategoria_id: UUID, referencia: Objeto, ip: str | None
    ) -> Objeto:
        params = referencia | {"admin": admin.id, "subcategoria": subcategoria_id, "ip": ip}
        with self._uow.transaccion(admin.id) as conn:
            if conn.execute(SQL_EXISTE_SUBCATEGORIA, (subcategoria_id,)).fetchone() is None:
                raise NoEncontrado("Subcategoría no encontrada")
            conn.execute(SQL_REFERENCIA, params)
        guardada: Objeto = self._subcategoria(admin, subcategoria_id)["referencia"]
        return guardada
