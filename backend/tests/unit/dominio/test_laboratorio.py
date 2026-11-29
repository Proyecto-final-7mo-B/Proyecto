"""Reglas del Laboratorio: semana por omisión, hábitos relacionados y los textos de cada tipo."""

import uuid
from datetime import date

import pytest

from kaizen.dominio.reglas import laboratorio as lab
from kaizen.dominio.reglas.laboratorio import HabitoLaboratorio


def habito(nombre: str, categoria: str, subcategoria: str, clave: str | None) -> HabitoLaboratorio:
    return HabitoLaboratorio(uuid.uuid4(), nombre, categoria, subcategoria, clave)


CAMINAR = habito("Caminar", "Ejercicio", "Actividad aeróbica moderada", "aerobico_moderado")
CORRER = habito("Correr", "Ejercicio", "Actividad aeróbica vigorosa", "aerobico_vigoroso")
DORMIR = habito("Dormir 8 h", "Salud", "Sueño", "sueno")
HABITOS = [CAMINAR, CORRER, DORMIR]


def test_semana_por_omision_es_la_ultima_completa() -> None:
    assert lab.semana_por_omision(date(2026, 11, 28)) == "2026-W47"  # sábado de la W48
    assert lab.semana_por_omision(date(2026, 1, 5)) == "2026-W01"  # lunes: la anterior
    assert lab.semana_iso(date(2027, 1, 1)) == "2026-W53"  # 2026 tiene 53 semanas ISO


def test_relaciona_por_clave_luego_por_subcategoria_y_luego_por_categoria() -> None:
    assert lab.relacionados({"subcategoria_clave": "sueno", "categoria": "Ejercicio"}, HABITOS) == [
        DORMIR
    ]
    assert lab.relacionados({"subcategoria": "Actividad aeróbica vigorosa"}, HABITOS) == [CORRER]
    assert lab.relacionados({"categoria": "Ejercicio"}, HABITOS) == [CAMINAR, CORRER]
    assert lab.relacionados({"categoria": "Lectura"}, HABITOS) == []


@pytest.mark.parametrize(
    ("delta", "esperado"),
    [
        (0.84, "tu energía promedio es 0.8 puntos mayor"),
        (-1.26, "tu energía promedio es 1.3 puntos menor"),
    ],
)
def test_asociacion_con_el_signo_del_delta(delta: float, esperado: str) -> None:
    p = {"tipo": "asociacion", "categoria": "Ejercicio", "variable": "energia", "delta": delta}
    assert lab.texto(p, []) == f"Los días que cumples tus hábitos de Ejercicio, {esperado}"


def test_asociacion_de_animo() -> None:
    p = {"tipo": "asociacion", "categoria": "Salud", "variable": "animo", "delta": 0.5}
    assert "tu ánimo promedio es 0.5 puntos mayor" in lab.texto(p, [])


def test_franja_horaria_con_acento() -> None:
    p = {"tipo": "franja_horaria", "categoria": "Ejercicio", "franja": "manana"}
    assert (
        lab.texto(p, []) == "Cumples más tus hábitos de Ejercicio cuando los registras en la mañana"
    )


def test_riesgo_de_abandono() -> None:
    p = {"tipo": "riesgo_abandono", "categoria": "Salud", "cumplimiento_7d": 33.3}
    assert lab.texto(p, []) == (
        "Tu constancia en Salud bajó esta semana (33 %): un paso más pequeño puede ayudar"
    )


def test_capsula_usa_el_habito_si_es_uno_y_la_subcategoria_si_son_varios() -> None:
    p = {"tipo": "capsula_cercana", "subcategoria": "Sueño", "dias_restantes": 2}
    assert lab.texto(p, [DORMIR]) == "A tu cápsula de Dormir 8 h le faltan 2 días de racha"
    assert lab.texto(p, [DORMIR, DORMIR]) == "A tu cápsula de Sueño le faltan 2 días de racha"
    assert lab.texto(p | {"dias_restantes": 1}, [DORMIR]).endswith("le falta 1 día de racha")


@pytest.mark.parametrize(
    ("zona", "frase"),
    [
        ("bajo", "está por debajo de lo que recomienda la evidencia"),
        ("optimo", "está dentro de lo que recomienda la evidencia"),
        ("alto", "está arriba de lo que recomienda la evidencia"),
        ("excesivo", "pasa de lo recomendado: más no siempre es mejor"),
    ],
)
def test_rango_de_evidencia_por_zona(zona: str, frase: str) -> None:
    p = {"tipo": "rango_evidencia", "subcategoria": "Actividad aeróbica moderada", "zona": zona}
    assert lab.texto(p, []) == f"Tu actividad aeróbica moderada de la semana {frase}"


def test_cita_de_rango_semana_y_dia() -> None:
    semana = {"volumen": 120.0, "unidad_base": "min", "periodo": "semana"}
    semana |= {"optimo_desde": 150.0, "optimo_hasta": 300.0}
    assert lab.frase_volumen(semana) == (
        "Llevas 120 min esta semana; lo recomendado es 150–300 min"
    )
    dia = {"volumen": 6.75, "unidad_base": "h", "periodo": "dia", "optimo_hasta": 9.0}
    dia |= {"optimo_desde": None}
    assert lab.frase_volumen(dia) == "Llevas 6.8 h al día en promedio; lo recomendado es hasta 9 h"


def test_habito_formado() -> None:
    p = {"tipo": "habito_formado", "subcategoria_clave": "sueno", "subcategoria": "Sueño"}
    p |= {"dias": 66}
    assert lab.texto(p, [DORMIR]) == (
        "Dormir 8 h llegó a 66 días de práctica: la mediana científica para volverse automático"
    )


def test_completar_agrega_habitos_texto_y_cambia_la_cita() -> None:
    p = {
        "tipo": "rango_evidencia",
        "categoria": "Ejercicio",
        "subcategoria": "Actividad aeróbica moderada",
        "subcategoria_clave": "aerobico_moderado",
        "zona": "bajo",
        "volumen": 120.0,
        "unidad_base": "min",
        "periodo": "semana",
        "optimo_desde": 150.0,
        "optimo_hasta": 300.0,
        "maximo": None,
        "cita": "OMS 2020: 150 a 300 min por semana",
    }
    salida = lab.completar(p, HABITOS)
    assert salida["habitos"] == [{"id": str(CAMINAR.id), "nombre": "Caminar"}]
    assert salida["cita"].startswith("Llevas 120 min esta semana")
    assert "OMS" not in salida["cita"]  # la cita de la fuente solo va en el detalle del hábito
    assert p["cita"].startswith("OMS")  # no cambia el documento original


def test_tipos_desconocidos_se_ignoran() -> None:
    p = [{"tipo": "nuevo_tipo", "categoria": "Ejercicio"}, {"tipo": "riesgo_abandono"}]
    p[1] |= {"categoria": "Salud", "cumplimiento_7d": 20.0}
    assert [x["tipo"] for x in lab.completar_todas(p, HABITOS)] == ["riesgo_abandono"]
