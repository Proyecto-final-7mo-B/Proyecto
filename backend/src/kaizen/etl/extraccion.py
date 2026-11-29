"""Etapa 1 · Extraer: lee la réplica de PostgreSQL como `kaizen_etl` (solo lectura, sin columnas
personales).

Nunca pide nombre ni correo del usuario, ni el nombre del hábito o el mensaje de la cápsula: el rol
no los puede leer o no se seleccionan. Las consultas son fijas (sin texto del usuario), así que no
hay inyección posible.
"""

from collections.abc import Callable
from dataclasses import dataclass, fields
from typing import Any, LiteralString

import pandas as pd
import psycopg

CONSULTAS: dict[str, LiteralString] = {
    "usuarios": """
        SELECT id::text AS usuario_id, region::text AS region, fecha_registro::date AS registro FROM
        kaizen.usuario
""",
    "categorias": """
        SELECT id::text AS categoria_id, clave AS categoria_clave, nombre AS categoria, orden FROM
        kaizen.categoria
""",
    "subcategorias": """
        SELECT s.id::text AS subcategoria_id, s.clave AS subcategoria_clave, s.nombre AS
        subcategoria, s.sentido, s.categoria_id::text AS categoria_id FROM kaizen.subcategoria s
""",
    "unidades": """
        SELECT subcategoria_id::text AS subcategoria_id, unidad, factor_a_base::float8 AS
        factor_a_base FROM kaizen.unidad_subcategoria
""",
    "habitos": """
        SELECT id::text AS habito_id, usuario_id::text AS usuario_id, region::text AS region,
        categoria_id::text AS categoria_id, subcategoria_id::text AS subcategoria_id,
        frecuencia_tipo, dias_semana, veces_semana, meta::float8 AS meta, unidad,
        fecha_creacion::date AS creado, activo, prioridad FROM kaizen.habito
""",
    "registros": """
        SELECT habito_id::text AS habito_id, usuario_id::text AS usuario_id, fecha, cumplido,
        valor::float8 AS valor, origen, registrado_en FROM kaizen.registro
""",
    "senales": """
        SELECT usuario_id::text AS usuario_id, fecha, animo, energia FROM kaizen.senal_diaria
""",
    "niveles": """
        SELECT habito_id::text AS habito_id, nivel, meta_valor::float8 AS meta, vigente_desde FROM
        kaizen.nivel_habito
""",
    "rachas": """
        SELECT habito_id::text AS habito_id, racha_actual, racha_maxima FROM kaizen.racha
""",
    "capsulas": """
        SELECT habito_id::text AS habito_id, usuario_id::text AS usuario_id, racha_objetivo, estado,
        creada_en::date AS creada, abierta_en::date AS abierta FROM kaizen.capsula
""",
    "sugerencias": """
        SELECT habito_id::text AS habito_id, tipo, motivo, estado, resuelta_en::date AS resuelta
        FROM kaizen.sugerencia_ajuste
""",
    "logros": """
        SELECT usuario_id::text AS usuario_id, logro_clave, obtenido_en::date AS obtenido FROM
        kaizen.logro_usuario
""",
    "evidencia": """
        SELECT habito_id::text AS habito_id, zona FROM kaizen.v_habito_evidencia
""",
    "referencias": """
        SELECT s.clave AS subcategoria_clave, s.nombre AS subcategoria, s.sentido, c.clave AS
        categoria_clave, r.periodo, r.unidad_base, r.optimo_desde::float8 AS optimo_desde,
        r.optimo_hasta::float8 AS optimo_hasta, r.maximo::float8 AS maximo, r.piso_bajada::float8 AS
        piso_bajada, r.cita, r.fuentes, r.url, r.confianza, r.nota FROM kaizen.referencia_cientifica
        r JOIN kaizen.subcategoria s ON s.id = r.subcategoria_id JOIN kaizen.categoria c ON c.id =
        s.categoria_id
""",
}


@dataclass
class DatosOrigen:
    """Las tablas extraídas, una por DataFrame (mismos nombres que `CONSULTAS`)."""

    usuarios: pd.DataFrame
    categorias: pd.DataFrame
    subcategorias: pd.DataFrame
    unidades: pd.DataFrame
    habitos: pd.DataFrame
    registros: pd.DataFrame
    senales: pd.DataFrame
    niveles: pd.DataFrame
    rachas: pd.DataFrame
    capsulas: pd.DataFrame
    sugerencias: pd.DataFrame
    logros: pd.DataFrame
    evidencia: pd.DataFrame
    referencias: pd.DataFrame

    def filas(self) -> dict[str, int]:
        return {f.name: len(getattr(self, f.name)) for f in fields(self)}


def _a_dataframe(cursor: psycopg.Cursor[Any]) -> pd.DataFrame:
    columnas = [d.name for d in cursor.description or []]
    return pd.DataFrame(cursor.fetchall(), columns=columnas)


class ExtractorPostgres:
    """Lee todas las tablas en una sola transacción de solo lectura (una foto consistente de la
    réplica).
    """

    def __init__(self, conectar: Callable[[], psycopg.Connection[Any]]) -> None:
        self._conectar = conectar

    def extraer(self) -> DatosOrigen:
        tablas: dict[str, pd.DataFrame] = {}
        with self._conectar() as conexion:
            conexion.read_only = True
            conexion.isolation_level = psycopg.IsolationLevel.REPEATABLE_READ
            with conexion.transaction(), conexion.cursor() as cursor:
                for nombre, sql in CONSULTAS.items():
                    cursor.execute(sql)
                    tablas[nombre] = _a_dataframe(cursor)
        return DatosOrigen(**tablas)
