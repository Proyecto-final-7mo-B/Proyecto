"""Casos de uso del panel de administración (contrato v1.9, §6.10).

Usuarios, métricas y clúster; y el catálogo: categorías, subcategorías y referencias científicas.

Dos barreras: el rol del token (aquí, 403) y los procedimientos de la base, que vuelven a
comprobar que quien llama es admin activo (KZ010) y dejan todo en la bitácora. El admin nunca
ve el nombre ni el correo completos: `v_usuario_admin` los entrega enmascarados.
"""

from uuid import UUID

from kaizen.aplicacion.puertos import FiltroUsuarios, Objeto, RepositorioAdmin, UsuarioActual
from kaizen.aplicacion.servicios.analitica import ServicioAnalitica
from kaizen.dominio.excepciones import (
    AnaliticaNoDisponible,
    NoEncontrado,
    RolInsuficiente,
    ServicioNoDisponible,
)
from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac

RESUMEN = ("usuarios_activos", "variacion", "cumplimiento_global")


def exigir_admin(usuario: UsuarioActual) -> None:
    """Primera barrera: el rol del token. La base lo vuelve a comprobar (KZ010)."""
    if usuario.rol != "admin":
        raise RolInsuficiente("Se necesita el rol de administrador")


class ServicioAdmin:
    def __init__(
        self, repo: RepositorioAdmin, hmac: GeneradorHmac, analitica: ServicioAnalitica
    ) -> None:
        self._repo = repo
        self._hmac = hmac
        self._analitica = analitica

    def usuarios(
        self,
        admin: UsuarioActual,
        region: str | None,
        rol: str | None,
        suspendido: bool | None,
        email: str | None,
        pagina: int,
        por_pagina: int,
    ) -> Objeto:
        """Lista paginada. El correo se busca solo exacto: por su HMAC en directorio_usuarios."""
        exigir_admin(admin)
        filtro = FiltroUsuarios(
            region=region,
            rol=rol,
            suspendido=suspendido,
            email_hmac=self._hmac.correo(email) if email else None,
            pagina=pagina,
            por_pagina=por_pagina,
        )
        elementos, total = self._repo.usuarios(admin, filtro)
        return {"elementos": elementos, "pagina": pagina, "por_pagina": por_pagina, "total": total}

    def suspender(
        self,
        admin: UsuarioActual,
        usuario_id: UUID,
        suspendido: bool,
        motivo: str | None,
        ip: str | None,
    ) -> Objeto:
        """Suspender cierra todas las sesiones del usuario; reactivar no le devuelve ninguna."""
        exigir_admin(admin)
        if usuario_id == admin.id:  # la base también lo rechaza (KZ010)
            raise RolInsuficiente("Un administrador no puede suspender su propia cuenta")
        self._repo.suspender(admin, usuario_id, suspendido, motivo, ip)
        usuario = self._repo.usuario(admin, usuario_id)
        if usuario is None:  # pragma: no cover - el procedimiento ya revisó que existe
            raise NoEncontrado("Usuario no encontrado")
        return usuario

    def metricas(self, admin: UsuarioActual) -> Objeto:
        """El resumen sale del ETL (MongoDB); si no responde, esos números van en null."""
        exigir_admin(admin)
        try:
            resumen = self._analitica.panel(admin).get("resumen") or {}
        except AnaliticaNoDisponible:
            resumen = {}
        return {
            "resumen": {k: resumen.get(k) for k in RESUMEN}
            | {"categorias_activas": self._repo.categorias_activas(admin)},
            "por_region": self._repo.metricas_region(admin),
        }

    # ------------------------------------------------------------- catálogo

    def catalogo(self, admin: UsuarioActual) -> list[Objeto]:
        exigir_admin(admin)
        return self._repo.catalogo(admin)

    def crear_categoria(self, admin: UsuarioActual, nombre: str, ip: str | None) -> Objeto:
        exigir_admin(admin)
        return self._repo.crear_categoria(admin, nombre, ip)

    def actualizar_categoria(
        self,
        admin: UsuarioActual,
        categoria_id: UUID,
        nombre: str | None,
        activa: bool | None,
        ip: str | None,
    ) -> Objeto:
        """Desactivar una categoría la esconde de /categorias; los hábitos que ya la usan siguen."""
        exigir_admin(admin)
        return self._repo.actualizar_categoria(admin, categoria_id, nombre, activa, ip)

    def crear_subcategoria(
        self,
        admin: UsuarioActual,
        categoria_id: UUID,
        nombre: str,
        sentido: str,
        unidades: list[str],
        ip: str | None,
    ) -> Objeto:
        """Nace sin referencia científica y con unidades sin conversión (factor_a_base null)."""
        exigir_admin(admin)
        return self._repo.crear_subcategoria(admin, categoria_id, nombre, sentido, unidades, ip)

    def actualizar_subcategoria(
        self,
        admin: UsuarioActual,
        subcategoria_id: UUID,
        nombre: str | None,
        activa: bool | None,
        ip: str | None,
    ) -> Objeto:
        exigir_admin(admin)
        return self._repo.actualizar_subcategoria(admin, subcategoria_id, nombre, activa, ip)

    def guardar_referencia(
        self, admin: UsuarioActual, subcategoria_id: UUID, referencia: Objeto, ip: str | None
    ) -> Objeto:
        """El rango científico de la subcategoría. La base revisa la unidad base (factor 1)."""
        exigir_admin(admin)
        return self._repo.guardar_referencia(admin, subcategoria_id, referencia, ip)

    def cluster(self, admin: UsuarioActual) -> Objeto:
        """B7, pendiente: falta el certificado de cliente para consultar Patroni."""
        exigir_admin(admin)
        raise ServicioNoDisponible("El estado del clúster todavía no está disponible")
