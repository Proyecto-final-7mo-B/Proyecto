"""El proceso completo: extraer → limpiar → seudonimizar → transformar → cargar → Laboratorio →
indicadores → gráficas → cerrar.

- **Cuándo:** lo lanza `kaizen-etl.timer` en el HomeLab, 5 minutos después de encender y luego cada
  3 horas.
- **Qué escribe:** una vez al día (o si nunca ha corrido) reescribe todo el historial; en las demás
  corridas solo los últimos 3 días y las 2 semanas más recientes del Laboratorio (los indicadores
  siempre se recalculan completos).
- **Si falla:** `etl_control` queda con `estado: "fallo"` y el error; la siguiente corrida vuelve a
  calcular todo.
"""

import logging
import time
from collections.abc import Callable
from datetime import UTC, date, datetime, timedelta
from functools import cache
from pathlib import Path
from typing import Any
from uuid import UUID

import pandas as pd

from kaizen import __version__
from kaizen.etl.archivos import LectorArchivos, escribir_csv, escribir_json, exportar
from kaizen.etl.carga import Base, CargadorMongo
from kaizen.etl.dias import expandir
from kaizen.etl.extraccion import DatosOrigen
from kaizen.etl.indicadores import GeneradorIndicadores
from kaizen.etl.laboratorio import AnalizadorLaboratorio
from kaizen.etl.limpieza import Contexto, Limpiador
from kaizen.etl.transformacion import (
    documentos_metricas,
    documentos_referencias,
    documentos_resumen,
    enriquecer,
    por_usuario_dia,
)
from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac
from kaizen.reportes.graficas import generar_todas

log = logging.getLogger("kaizen.etl")

DIAS_INCREMENTAL = 3
SEMANAS_COMPLETO = 13
SEMANAS_INCREMENTAL = 2
CADA_COMPLETO = timedelta(hours=24)


def con_reintentos[T](
    fn: Callable[[], T],
    que: str,
    errores: tuple[type[Exception], ...],
    intentos: int = 30,
    pausa: float = 10,
) -> T:
    """Al encender el HomeLab, MongoDB y el túnel tardan en responder: se reintenta 5 minutos."""
    for i in range(1, intentos + 1):
        try:
            return fn()
        except errores as e:
            if i == intentos:
                raise
            log.info(
                "%s todavía no responde (%s); reintento %d/%d", que, type(e).__name__, i, intentos
            )
            time.sleep(pausa)
    raise RuntimeError("inalcanzable")  # pragma: no cover


class ProcesoEtl:
    def __init__(
        self,
        extraer: Callable[[], DatosOrigen],
        base: Base,
        llave_hex: str,
        salidas: Path,
        hoy: date,
        ahora: datetime,
        datos_sinteticos: bool = True,
        cada_horas: int = 3,
        control_previo: dict[str, Any] | None = None,
    ) -> None:
        self._extraer = extraer
        self._base = base
        self._cargador = CargadorMongo(base)
        self._hmac = GeneradorHmac(llave_hex)
        self._salidas = salidas
        self.hoy = hoy
        self.ahora = ahora
        self._sinteticos = datos_sinteticos
        self._cada_horas = cada_horas
        self._previo = control_previo or {}
        self.etapas: dict[str, float] = {}

    def es_completa(self) -> bool:
        ultima = self._previo.get("ultima_completa")
        if self._previo.get("estado") != "ok" or not isinstance(ultima, datetime):
            return True
        if ultima.tzinfo is None:
            ultima = ultima.replace(tzinfo=UTC)
        return self.ahora - ultima >= CADA_COMPLETO

    def _etapa[T](self, nombre: str, fn: Callable[[], T]) -> T:
        inicio = time.monotonic()
        resultado = fn()
        self.etapas[nombre] = round(time.monotonic() - inicio, 2)
        log.info("etapa %-14s %6.1f s", nombre, self.etapas[nombre])
        return resultado

    def correr(self) -> dict[str, Any]:
        inicio = time.monotonic()
        completa = self.es_completa()
        sdn = cache(lambda uid: self._hmac.usuario(UUID(uid)))

        origen = self._etapa("extraer", self._extraer)
        # Registros y señales importados (CSV/JSON en <salidas>/entrada/): la misma limpieza
        lector = LectorArchivos(self._salidas / "entrada")
        dueno = dict(zip(origen.habitos["habito_id"], origen.habitos["usuario_id"], strict=True))
        imp_registros, imp_senales = lector.registros(dueno), lector.senales()
        importados = {
            "archivos": lector.leidos,
            "ilegibles": lector.ilegibles,
            "registros": len(imp_registros),
            "senales": len(imp_senales),
        }
        if len(imp_registros):
            origen.registros = pd.concat([origen.registros, imp_registros], ignore_index=True)
        if len(imp_senales):
            origen.senales = pd.concat([origen.senales, imp_senales], ignore_index=True)
        ctx = Contexto(
            hoy=self.hoy,
            creacion_por_habito=dict(
                zip(origen.habitos["habito_id"], origen.habitos["creado"], strict=True)
            ),
            meta_por_habito=dict(
                zip(origen.habitos["habito_id"], origen.habitos["meta"], strict=True)
            ),
            usuarios=frozenset(origen.usuarios["usuario_id"]),
        )
        limpio = self._etapa(
            "limpiar", lambda: Limpiador().limpiar(origen.registros, origen.senales, ctx)
        )
        origen.registros, origen.senales = limpio.registros, limpio.senales

        dias = self._etapa(
            "transformar",
            lambda: enriquecer(
                expandir(
                    origen.habitos, origen.registros, origen.niveles, origen.capsulas, self.hoy
                ),
                origen,
            ),
        )
        usuario_dia = por_usuario_dia(dias, origen.usuarios)
        desde = (
            dias["fecha"].min()
            if completa and len(dias)
            else self.hoy - timedelta(days=DIAS_INCREMENTAL)
        )
        if pd.isna(desde):
            desde = self.hoy

        escritos: dict[str, int] = {}

        def cargar() -> None:
            escritos["resumen_diario"] = self._cargador.guardar(
                "resumen_diario",
                documentos_resumen(
                    dias, usuario_dia, origen.senales, origen.logros, sdn, desde, self.ahora
                ),
            )
            escritos["metricas_globales"] = self._cargador.guardar(
                "metricas_globales",
                documentos_metricas(
                    dias, usuario_dia, origen.capsulas, origen.usuarios, desde, self.ahora
                ),
            )
            escritos["referencias"] = self._cargador.guardar(
                "referencias", documentos_referencias(origen.referencias)
            )

        self._etapa("cargar", cargar)

        regiones = dict(zip(origen.usuarios["usuario_id"], origen.usuarios["region"], strict=True))
        laboratorio = AnalizadorLaboratorio(origen.referencias, regiones, self.hoy)
        semanas = SEMANAS_COMPLETO if completa else SEMANAS_INCREMENTAL
        escritos["perspectivas_semanales"] = self._etapa(
            "laboratorio",
            lambda: self._cargador.guardar(
                "perspectivas_semanales",
                laboratorio.documentos(dias, origen.senales, sdn, semanas, self.ahora),
            ),
        )

        generador = GeneradorIndicadores(
            origen, dias, usuario_dia, origen.senales, self.hoy, self._sinteticos, self.ahora
        )
        indicadores = self._etapa("indicadores", generador.todos)
        resumen = generador.resumen()
        escritos["indicadores"] = self._cargador.guardar("indicadores", indicadores)

        graficas: list[str] = []
        try:
            rutas = self._etapa(
                "graficas", lambda: generar_todas(indicadores, self._salidas / "reportes")
            )
            graficas = [p.name for p in rutas]
        except Exception as e:  # noqa: BLE001 - una gráfica rota no debe tumbar la analítica del panel
            log.warning("no se pudieron generar las gráficas: %s", e)

        vigentes = {sdn(u) for u in origen.usuarios["usuario_id"]}
        escritos["cuentas_canceladas_borradas"] = self._cargador.borrar_cuentas_canceladas(vigentes)

        duracion = round(time.monotonic() - inicio, 1)
        etl = {
            "version": __version__,
            "completa": completa,
            "escrito_desde": datetime(desde.year, desde.month, desde.day, tzinfo=UTC),
            "duracion_s": duracion,
            "etapas": self.etapas,
            "filas": origen.filas(),
            "escritos": escritos,
            "cuarentena": limpio.por_regla,
            "importados": importados,
            "graficas": graficas,
            "exportes": ["panel.json", "indicadores.csv", "regiones.csv"],
        }
        panel = {
            "_id": "actual",
            "generado_en": self.ahora,
            "proxima_corrida": self.ahora + timedelta(hours=self._cada_horas),
            "datos_sinteticos": self._sinteticos,
            "resumen": resumen,
            "indicadores": [{k: v for k, v in i.items() if k != "_id"} for i in indicadores],
            "etl": etl,
        }
        self._cargador.guardar("panel_admin", [panel])
        exportar(self._salidas / "exportes", panel, indicadores)
        control = {
            "_id": "marca",
            "estado": "ok",
            "error": None,
            "ultima_corrida": self.ahora,
            "ultima_completa": self.ahora if completa else self._previo.get("ultima_completa"),
            **{k: v for k, v in etl.items() if k not in ("graficas", "exportes")},
        }
        self._cargador.guardar("etl_control", [control])
        self._escribir_reportes(etl, limpio.cuarentena)
        return etl

    def _escribir_reportes(self, etl: dict[str, Any], cuarentena: pd.DataFrame) -> None:
        """El reporte de calidad (JSON) y la cuarentena (JSON y CSV), con escritura atómica."""
        escribir_json(
            self._salidas / "calidad" / "ultima_corrida.json", {"fecha": self.ahora, **etl}
        )
        if len(cuarentena):
            nombre = f"cuarentena_{self.hoy.isoformat()}"
            filas = cuarentena.to_dict(orient="records")
            escribir_json(self._salidas / "cuarentena" / f"{nombre}.json", filas)
            escribir_csv(
                self._salidas / "cuarentena" / f"{nombre}.csv", filas, list(cuarentena.columns)
            )


def registrar_fallo(base: Base, ahora: datetime, error: BaseException) -> None:
    """Deja el fallo en `etl_control` sin tocar `ultima_completa` (la siguiente corrida recalcula
    todo).
    """
    CargadorMongo(base).guardar(
        "etl_control",
        [
            {
                "_id": "marca",
                "estado": "fallo",
                "error": f"{type(error).__name__}: {error}"[:500],
                "ultima_corrida": ahora,
            }
        ],
    )
