"""Laboratorio (F2): completar las perspectivas que deja el ETL en MongoDB (contrato v1.8, §6.8).

MongoDB no guarda textos, ids ni nombres de hábitos (privacidad). Aquí, con funciones puras:
- `relacionados`: qué hábitos activos del usuario tienen que ver con cada perspectiva;
- `texto`: la frase en español. Siempre una asociación, nunca una causa ("los días que…");
- `completar`: la perspectiva lista para la app (en rango_evidencia, `cita` pasa a ser la frase
  con el volumen; la cita corta de la fuente solo se ve en el detalle del hábito, regla 27-nov).
"""

from dataclasses import dataclass
from datetime import date, timedelta
from typing import Any
from uuid import UUID

SEMANA_ISO = r"^\d{4}-W\d{2}$"
TIPOS = frozenset(
    {
        "asociacion",
        "franja_horaria",
        "riesgo_abandono",
        "capsula_cercana",
        "rango_evidencia",
        "habito_formado",
    }
)
VARIABLES = {"animo": "ánimo", "energia": "energía"}
FRANJAS = {"manana": "mañana", "tarde": "tarde", "noche": "noche"}
ZONAS = {
    "bajo": "está por debajo de lo que recomienda la evidencia",
    "optimo": "está dentro de lo que recomienda la evidencia",
    "alto": "está arriba de lo que recomienda la evidencia",
    "excesivo": "pasa de lo recomendado: más no siempre es mejor",
}


@dataclass(frozen=True, slots=True)
class HabitoLaboratorio:
    """Un hábito activo del usuario, con los nombres con que el ETL lo agrupa."""

    id: UUID
    nombre: str
    categoria: str
    subcategoria: str
    subcategoria_clave: str | None


def semana_iso(dia: date) -> str:
    """La semana ISO de un día, como la escribe el ETL: "2026-W47"."""
    anio, numero, _ = dia.isocalendar()
    return f"{anio}-W{numero:02d}"


def semana_por_omision(hoy: date) -> str:
    """La última semana completa: la semana ISO de hoy − 7 días (en la zona del usuario)."""
    return semana_iso(hoy - timedelta(days=7))


def relacionados(
    perspectiva: dict[str, Any], habitos: list[HabitoLaboratorio]
) -> list[HabitoLaboratorio]:
    """Por subcategoria_clave si viene; si no, por subcategoría (nombre); si no, por categoría."""
    if perspectiva.get("subcategoria_clave"):
        clave = perspectiva["subcategoria_clave"]
        return [h for h in habitos if h.subcategoria_clave == clave]
    if perspectiva.get("subcategoria"):
        return [h for h in habitos if h.subcategoria == perspectiva["subcategoria"]]
    return [h for h in habitos if h.categoria == perspectiva.get("categoria")]


def _numero(valor: float) -> str:
    """120.0 -> "120"; 7.25 -> "7.3" (un decimal como máximo)."""
    return f"{valor:.1f}".removesuffix(".0")


def _minuscula(texto: str) -> str:
    return texto[:1].lower() + texto[1:]


def _nombre(perspectiva: dict[str, Any], habitos: list[HabitoLaboratorio]) -> str:
    """El hábito si es uno solo; si son varios (o ninguno), la subcategoría o la categoría."""
    if len(habitos) == 1:
        return habitos[0].nombre
    return str(perspectiva.get("subcategoria") or perspectiva.get("categoria") or "tu hábito")


def frase_volumen(p: dict[str, Any]) -> str:
    """Lo que va en `cita` de rango_evidencia: cuánto lleva y qué se recomienda."""
    unidad = p.get("unidad_base", "")
    cuando = "al día en promedio" if p.get("periodo") == "dia" else "esta semana"
    llevas = f"Llevas {_numero(p['volumen'])} {unidad} {cuando}"
    hasta = _numero(p["optimo_hasta"])
    if p.get("optimo_desde") is None:
        return f"{llevas}; lo recomendado es hasta {hasta} {unidad}"
    return f"{llevas}; lo recomendado es {_numero(p['optimo_desde'])}–{hasta} {unidad}"


def texto(p: dict[str, Any], habitos: list[HabitoLaboratorio]) -> str:
    """La frase en español de cada tipo (tabla de textos del PDF de analítica v1.8)."""
    tipo = p["tipo"]
    categoria = p.get("categoria", "")
    if tipo == "asociacion":
        variable = VARIABLES.get(p["variable"], p["variable"])
        sentido = "mayor" if p["delta"] >= 0 else "menor"
        return (
            f"Los días que cumples tus hábitos de {categoria}, tu {variable} promedio es "
            f"{abs(p['delta']):.1f} puntos {sentido}"
        )
    if tipo == "franja_horaria":
        franja = FRANJAS.get(p["franja"], p["franja"])
        return f"Cumples más tus hábitos de {categoria} cuando los registras en la {franja}"
    if tipo == "riesgo_abandono":
        return (
            f"Tu constancia en {categoria} bajó esta semana ({p['cumplimiento_7d']:.0f} %): "
            "un paso más pequeño puede ayudar"
        )
    if tipo == "capsula_cercana":
        dias = int(p["dias_restantes"])
        falta = "le falta 1 día" if dias == 1 else f"le faltan {dias} días"
        return f"A tu cápsula de {_nombre(p, habitos)} {falta} de racha"
    if tipo == "rango_evidencia":
        que = _minuscula(str(p.get("subcategoria") or categoria))
        return f"Tu {que} de la semana {ZONAS.get(p['zona'], ZONAS['optimo'])}"
    # habito_formado
    return (
        f"{_nombre(p, habitos)} llegó a {p.get('dias', 66)} días de práctica: "
        "la mediana científica para volverse automático"
    )


def completar(p: dict[str, Any], habitos: list[HabitoLaboratorio]) -> dict[str, Any]:
    """La perspectiva del ETL más `habitos` y `texto` (y `cita` en rango_evidencia)."""
    suyos = relacionados(p, habitos)
    salida = dict(p)
    salida["habitos"] = [{"id": str(h.id), "nombre": h.nombre} for h in suyos]
    salida["texto"] = texto(p, suyos)
    if p["tipo"] == "rango_evidencia":
        salida["cita"] = frase_volumen(p)
    return salida


def completar_todas(
    perspectivas: list[dict[str, Any]], habitos: list[HabitoLaboratorio]
) -> list[dict[str, Any]]:
    """Solo los 6 tipos que conoce la app: un tipo nuevo del ETL se ignora hasta que se acuerde."""
    return [completar(p, habitos) for p in perspectivas if p.get("tipo") in TIPOS]
