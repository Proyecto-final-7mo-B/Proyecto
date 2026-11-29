"""Cápsulas sobre PostgreSQL (implementa aplicacion.puertos.RepositorioCapsulas).

- kaizen_api no puede leer `mensaje_cifrado` (permiso por columnas): solo lo recibe de
  `CALL sp_abrir_capsula`, que revisa que la cápsula sea del usuario (KZ004) y que la racha ya
  llegó al objetivo (trigger T7, KZ005).
- `progreso` es la racha máxima desde que se selló: `fn_rachas(region, habito, creada_en::date)`,
  la misma cuenta que hace T7 (con el protector de 1 falla por semana).
- La RLS solo deja ver las cápsulas del usuario de la transacción.
"""

from typing import Any
from uuid import UUID

from psycopg import Error
from psycopg.rows import dict_row

from kaizen.aplicacion.puertos import CapsulaAbierta, NuevaCapsula, Objeto, UsuarioActual
from kaizen.dominio.excepciones import CapsulaSellada, HabitoArchivado, NoEncontrado
from kaizen.infraestructura.postgres.conexion import UnidadDeTrabajo

SQL_HABITO = "SELECT activo FROM habito WHERE region = %s AND id = %s"

SQL_CREAR = """
INSERT INTO capsula (id, region, habito_id, usuario_id, mensaje_cifrado, llave_version,
                     racha_objetivo, tiene_foto)
VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
"""

# creada_en::date usa la zona de la transacción: el día local en que se selló
SQL_CAPSULAS = """
SELECT c.id, c.habito_id, h.nombre AS habito_nombre, c.racha_objetivo,
       coalesce(r.racha_maxima, 0) AS progreso, c.estado, c.tiene_foto, c.creada_en, c.abierta_en
  FROM capsula c
  JOIN habito h ON h.region = c.region AND h.id = c.habito_id
  LEFT JOIN LATERAL fn_rachas(c.region, c.habito_id, c.creada_en::date) r ON true
 WHERE c.region = %(region)s AND c.usuario_id = %(usuario)s
   AND (%(estado)s::text IS NULL OR c.estado = %(estado)s::text)
   AND (%(id)s::uuid IS NULL OR c.id = %(id)s::uuid)
 ORDER BY c.creada_en DESC
"""

SQL_ABRIR = "CALL sp_abrir_capsula(%s, %s, %s, NULL, NULL)"
SQL_ABIERTA_EN = "SELECT abierta_en FROM capsula WHERE region = %s AND id = %s"


def capsula(fila: dict[str, Any]) -> Objeto:
    abierta = fila["estado"] == "abierta"
    return fila | {"se_puede_abrir": abierta or fila["progreso"] >= fila["racha_objetivo"]}


class RepositorioCapsulasPg:
    def __init__(self, uow: UnidadDeTrabajo) -> None:
        self._uow = uow

    def _leer(
        self, usuario: UsuarioActual, zona: str, estado: str | None, capsula_id: UUID | None
    ) -> list[Objeto]:
        params = {
            "region": usuario.region,
            "usuario": usuario.id,
            "estado": estado,
            "id": capsula_id,
        }
        with self._uow.transaccion(usuario.id, zona) as conn:
            filas = conn.cursor(row_factory=dict_row).execute(SQL_CAPSULAS, params).fetchall()
        return [capsula(f) for f in filas]

    def crear(self, usuario: UsuarioActual, zona: str, nueva: NuevaCapsula) -> Objeto:
        with self._uow.transaccion(usuario.id, zona) as conn:
            habito = conn.execute(SQL_HABITO, (usuario.region, nueva.habito_id)).fetchone()
            if habito is None:  # no existe o la RLS lo esconde (anti-IDOR)
                raise NoEncontrado("Hábito no encontrado")
            if not habito[0]:
                raise HabitoArchivado("El hábito está archivado")
            conn.execute(
                SQL_CREAR,
                (
                    nueva.id,
                    usuario.region,
                    nueva.habito_id,
                    usuario.id,
                    nueva.mensaje_cifrado,
                    nueva.llave_version,
                    nueva.racha_objetivo,
                    nueva.tiene_foto,
                ),
            )
        (creada,) = self._leer(usuario, zona, None, nueva.id)
        return creada

    def listar(self, usuario: UsuarioActual, zona: str, estado: str | None) -> list[Objeto]:
        return self._leer(usuario, zona, estado, None)

    def abrir(self, usuario: UsuarioActual, zona: str, capsula_id: UUID) -> CapsulaAbierta:
        try:
            with self._uow.transaccion(usuario.id, zona) as conn:
                fila = conn.execute(SQL_ABRIR, (usuario.region, usuario.id, capsula_id)).fetchone()
                abierta_en = conn.execute(SQL_ABIERTA_EN, (usuario.region, capsula_id)).fetchone()
        except Error as error:
            if error.sqlstate != "KZ005":  # en las cápsulas, KZ005 = la racha no llega
                raise
            (sellada,) = self._leer(usuario, zona, None, capsula_id)
            raise CapsulaSellada(sellada["progreso"], sellada["racha_objetivo"]) from error
        if fila is None or abierta_en is None:  # pragma: no cover - el CALL siempre responde
            raise NoEncontrado("Cápsula no encontrada")
        return CapsulaAbierta(bytes(fila[0]), fila[1], abierta_en[0])
