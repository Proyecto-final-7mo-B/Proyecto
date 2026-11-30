"""Casos de uso que leen la analítica del HomeLab (contrato v1.8).

- GET /admin/analitica: el documento `panel_admin` tal cual, con las fechas en texto.
- GET /admin/analitica/graficas/{codigo}: la gráfica de Matplotlib de un indicador (PNG, v1.11).
- GET /laboratorio/perspectivas: las perspectivas del usuario más sus hábitos y los textos.

La API no calcula nada de analítica: eso lo hace el ETL cada 3 horas. Aquí solo se lee, se da
formato y se completa con PostgreSQL (con la RLS del usuario). Las gráficas se dibujan con las
mismas clases de Matplotlib del ETL (`kaizen.reportes.graficas`) y los datos del panel.
"""

from collections.abc import Callable
from datetime import UTC, date, datetime, timedelta
from typing import Any
from zoneinfo import ZoneInfo

from kaizen.aplicacion.puertos import (
    FuenteAnalitica,
    Objeto,
    RepositorioLaboratorio,
    Seudonimizador,
    UsuarioActual,
)
from kaizen.dominio.excepciones import AnaliticaNoDisponible, NoEncontrado, RolInsuficiente
from kaizen.dominio.reglas import laboratorio


def instante(valor: Any) -> Any:
    """Un datetime como ISO 8601 en UTC con Z: "2026-11-28T18:20:04Z"."""
    if not isinstance(valor, datetime):
        return valor
    if valor.tzinfo is None:  # MongoDB guarda en UTC
        valor = valor.replace(tzinfo=UTC)
    return valor.astimezone(UTC).isoformat(timespec="seconds").replace("+00:00", "Z")


def dia(valor: Any) -> Any:
    """Un día guardado como ISODate a las 00:00 UTC, como "YYYY-MM-DD"."""
    if isinstance(valor, datetime):
        return instante(valor)[:10]
    if isinstance(valor, date):
        return valor.isoformat()
    return valor


def _texto_fechas(valor: Any) -> Any:
    """Cualquier otro datetime del documento pasa a instante (para que nunca falle el JSON)."""
    if isinstance(valor, dict):
        return {k: _texto_fechas(v) for k, v in valor.items()}
    if isinstance(valor, list):
        return [_texto_fechas(v) for v in valor]
    return instante(valor)


def formato_panel(doc: Objeto) -> Objeto:
    """Fechas del panel como dice el contrato §6.10: días como fecha, instantes con Z."""
    salida: Objeto = dict(doc)
    resumen = salida.get("resumen")
    if isinstance(resumen, dict) and "dia" in resumen:
        salida["resumen"] = resumen | {"dia": dia(resumen["dia"])}
    indicadores = []
    for indicador in salida.get("indicadores") or []:
        periodo = indicador.get("periodo")
        if isinstance(periodo, dict):
            periodo = {k: dia(v) for k, v in periodo.items()}
            indicador = indicador | {"periodo": periodo}
        indicadores.append(indicador)
    if "indicadores" in salida:
        salida["indicadores"] = indicadores
    resultado: Objeto = _texto_fechas(salida)
    return resultado


class ServicioAnalitica:
    def __init__(
        self,
        fuente: FuenteAnalitica,
        repo: RepositorioLaboratorio,
        seudonimos: Seudonimizador,
        reloj: Callable[[], datetime] = lambda: datetime.now(UTC),
        cache_segundos: int = 60,
        graficador: Callable[[Objeto], bytes] | None = None,
    ) -> None:
        self._fuente = fuente
        self._repo = repo
        self._seudonimos = seudonimos
        self._reloj = reloj
        self._cache = timedelta(seconds=cache_segundos)
        self._panel: tuple[datetime, Objeto] | None = None
        self._graficador = graficador
        # PNG por (código, generado_en): se dibuja una vez por corrida del ETL.
        self._graficas: dict[tuple[str, str], bytes] = {}

    def panel(self, usuario: UsuarioActual) -> Objeto:
        """Todo el panel de administración. Se guarda en memoria hasta 60 s."""
        if usuario.rol != "admin":
            raise RolInsuficiente("Se necesita el rol de administrador")
        ahora = self._reloj()
        if self._panel is not None and ahora - self._panel[0] < self._cache:
            return self._panel[1]
        doc = self._fuente.panel()
        if doc is None:
            raise AnaliticaNoDisponible("El ETL todavía no ha corrido")
        respuesta = formato_panel(doc)
        self._panel = (ahora, respuesta)
        return respuesta

    def grafica(self, usuario: UsuarioActual, codigo: str) -> bytes:
        """La gráfica de Matplotlib del indicador `codigo` (I1-I8) como PNG.

        Sale del mismo panel que GET /admin/analitica (rol admin, caché de 60 s, 503 si no hay ETL).
        La PNG se guarda mientras el ETL no deje un panel nuevo.
        """
        panel = self.panel(usuario)
        indicador = next(
            (
                i
                for i in panel.get("indicadores") or []
                if isinstance(i, dict) and i.get("codigo") == codigo
            ),
            None,
        )
        if indicador is None:
            raise NoEncontrado(f"No hay indicador {codigo}")
        clave = (codigo, str(panel.get("generado_en")))
        if clave not in self._graficas:
            dibujar = self._graficador or _graficar
            try:
                imagen = dibujar(indicador)
            except KeyError as e:  # una `grafica` que no conocemos
                raise NoEncontrado(f"No hay gráfica para {codigo}") from e
            # Solo las de la corrida actual: al llegar un panel nuevo, las anteriores sobran.
            self._graficas = {k: v for k, v in self._graficas.items() if k[1] == clave[1]}
            self._graficas[clave] = imagen
        return self._graficas[clave]

    def perspectivas(self, usuario: UsuarioActual, zona: str, semana: str | None) -> Objeto:
        """Perspectivas de una semana ISO; sin semana, la última completa en la zona del usuario."""
        if semana is None:
            hoy = self._reloj().astimezone(ZoneInfo(zona)).date()
            semana = laboratorio.semana_por_omision(hoy)
        doc = self._fuente.perspectivas(self._seudonimos.usuario(usuario.id), semana)
        if doc is None:
            return {
                "semana": semana,
                "datos_suficientes": False,
                "generado_en": None,
                "perspectivas": [],
            }
        crudas = doc.get("perspectivas") or []
        habitos = self._repo.habitos_activos(usuario, zona) if crudas else []
        return {
            "semana": semana,
            "datos_suficientes": bool(doc.get("datos_suficientes")),
            "generado_en": instante(doc.get("generado_en")),
            "perspectivas": _texto_fechas(laboratorio.completar_todas(crudas, habitos)),
        }


def _graficar(indicador: Objeto) -> bytes:
    """Matplotlib se importa hasta que se pide la primera gráfica (la API arranca más rápido)."""
    from kaizen.reportes.graficas import png

    return png(indicador)
