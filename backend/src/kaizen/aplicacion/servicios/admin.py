"""Casos de uso del panel de administración (contrato v1.9, §6.10).

Usuarios, métricas y clúster; y el catálogo: categorías, subcategorías y referencias científicas.
El clúster (v1.10) sale de `GET /cluster` de Patroni, traducido y sin direcciones internas.

Dos barreras: el rol del token (aquí, 403) y los procedimientos de la base, que vuelven a
comprobar que quien llama es admin activo (KZ010) y dejan todo en la bitácora. El admin nunca
ve el nombre ni el correo completos: `v_usuario_admin` los entrega enmascarados.
"""

from collections.abc import Callable
from datetime import UTC, datetime, timedelta
from typing import Any
from uuid import UUID

from kaizen.aplicacion.puertos import (
    FiltroUsuarios,
    FuenteCluster,
    Objeto,
    RepositorioAdmin,
    UsuarioActual,
)
from kaizen.aplicacion.servicios.analitica import ServicioAnalitica, instante
from kaizen.dominio.excepciones import (
    AnaliticaNoDisponible,
    NoEncontrado,
    RolInsuficiente,
    ServicioNoDisponible,
)
from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac

RESUMEN = ("usuarios_activos", "variacion", "cumplimiento_global")
ROLES = {"leader": "primario", "sync_standby": "sincrona"}  # cualquier otro: "replica"
EN_LINEA = ("running", "streaming")


def exigir_admin(usuario: UsuarioActual) -> None:
    """Primera barrera: el rol del token. La base lo vuelve a comprobar (KZ010)."""
    if usuario.rol != "admin":
        raise RolInsuficiente("Se necesita el rol de administrador")


class ServicioAdmin:
    def __init__(
        self,
        repo: RepositorioAdmin,
        hmac: GeneradorHmac,
        analitica: ServicioAnalitica,
        cluster: FuenteCluster | None = None,
        reloj: Callable[[], datetime] = lambda: datetime.now(UTC),
        cache_cluster_segundos: int = 10,
    ) -> None:
        self._repo = repo
        self._hmac = hmac
        self._analitica = analitica
        self._fuente_cluster = cluster
        self._reloj = reloj
        self._cache_cluster = timedelta(seconds=cache_cluster_segundos)
        self._cluster: tuple[datetime, Objeto] | None = None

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
        """El estado del clúster de Patroni (v1.10). Caché de 10 s para no pegarle a Patroni
        desde cada pestaña del panel; si ningún nodo responde, 503 (el panel oculta la tarjeta)."""
        exigir_admin(admin)
        ahora = self._reloj()
        if self._cluster is not None and ahora - self._cluster[0] < self._cache_cluster:
            return self._cluster[1]
        crudo = self._fuente_cluster.estado() if self._fuente_cluster is not None else None
        if crudo is None:
            raise ServicioNoDisponible("El estado del clúster no está disponible")
        respuesta = traducir_cluster(crudo, ahora)
        self._cluster = (ahora, respuesta)
        return respuesta


def _retraso(miembro: dict[str, Any]) -> int | None:
    """`lag` en bytes; None en el primario, si falta o si Patroni manda "unknown"."""
    if miembro.get("role") == "leader":
        return None
    lag = miembro.get("lag")
    return lag if isinstance(lag, int) and not isinstance(lag, bool) else None


def traducir_cluster(crudo: Objeto, consultado_en: datetime) -> Objeto:
    """De `GET /cluster` de Patroni a la forma del contrato. Nunca pasan host, api_url ni port:
    son direcciones internas."""
    miembros = sorted(
        (m for m in crudo.get("members") or [] if isinstance(m, dict)),
        key=lambda m: str(m.get("name", "")),
    )
    nodos = [
        {
            "nombre": str(m.get("name", "")),
            "rol": ROLES.get(str(m.get("role")), "replica"),
            "estado": m.get("state"),
            "timeline": m.get("timeline") if isinstance(m.get("timeline"), int) else None,
            "retraso_bytes": _retraso(m),
        }
        for m in miembros
    ]
    primario = next((str(m.get("name")) for m in miembros if m.get("role") == "leader"), None)
    return {
        "scope": crudo.get("scope"),
        "en_linea": sum(1 for n in nodos if n["estado"] in EN_LINEA),
        "total": len(nodos),
        "primario": primario,
        "nodos": nodos,
        "consultado_en": instante(consultado_en),
    }
