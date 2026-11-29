"""Cálculo de GET /progreso (función pura del dominio)."""

import uuid
from datetime import date, timedelta

from kaizen.dominio.reglas.progreso import (
    DatosProgreso,
    HabitoProgreso,
    ReferenciaOms,
    RegistroProgreso,
    anterior,
    calcular,
    rango,
)

LUNES = date(2026, 11, 23)  # semana 2026-W48
OMS = ReferenciaOms(150, 300, "OMS 2020: 150–300 min/semana")


def habito(**cambios: object) -> HabitoProgreso:
    base: dict[str, object] = {
        "id": uuid.uuid4(),
        "nombre": "Caminar",
        "categoria": "Ejercicio",
        "categoria_clave": "ejercicio",
        "subcategoria_clave": "aerobico_moderado",
        "frecuencia_tipo": "diaria",
        "dias_semana": None,
        "veces_semana": None,
        "creado": date(2026, 9, 1),
        "meta": 30.0,
        "meta_inicial": 30.0,
        "racha_maxima": 5,
        "factor_a_base": 1.0,
    }
    return HabitoProgreso(**(base | cambios))  # type: ignore[arg-type]


def cumplidos(h: HabitoProgreso, *dias: date, valor: float | None = None) -> list[RegistroProgreso]:
    return [RegistroProgreso(h.id, d, True, valor) for d in dias]


def test_rangos_de_periodo() -> None:
    assert rango("semana", date(2026, 11, 28)) == (LUNES, date(2026, 11, 29))
    assert rango("mes", date(2026, 2, 10)) == (date(2026, 2, 1), date(2026, 2, 28))
    assert rango("anio", date(2026, 7, 4)) == (date(2026, 1, 1), date(2026, 12, 31))
    assert anterior("semana", LUNES) == (date(2026, 11, 16), date(2026, 11, 22))
    assert anterior("mes", date(2026, 3, 1)) == (date(2026, 2, 1), date(2026, 2, 28))


def test_semana_con_dias_futuros() -> None:
    h = habito()
    jueves = LUNES + timedelta(days=3)
    datos = DatosProgreso([h], cumplidos(h, LUNES, LUNES + timedelta(days=1)), OMS)
    p = calcular("semana", jueves, datos)
    assert (p["desde"], p["hasta"]) == (LUNES, LUNES + timedelta(days=6))
    assert len(p["por_dia"]) == 7
    assert p["por_dia"][0] == {
        "fecha": LUNES,
        "programados": 1,
        "cumplidos": 1,
        "cumplimiento": 100,
    }
    assert p["por_dia"][2]["cumplimiento"] == 0  # el miércoles no lo hizo
    assert p["por_dia"][5]["cumplimiento"] is None  # el sábado todavía no llega
    assert p["cumplimiento"] == 50  # 2 de 4 días hasta el jueves
    assert p["habitos_activos"] == 1


def test_dias_semana_y_creacion() -> None:
    lmv = habito(frecuencia_tipo="dias_semana", dias_semana=1 + 4 + 16)  # lunes, miércoles, viernes
    nuevo = habito(nombre="Leer", creado=LUNES + timedelta(days=4))  # se creó el viernes
    domingo = LUNES + timedelta(days=6)
    datos = DatosProgreso([lmv, nuevo], cumplidos(lmv, LUNES), None)
    p = calcular("semana", domingo, datos)
    assert [d["programados"] for d in p["por_dia"]] == [1, 0, 1, 0, 2, 1, 1]
    por_nombre = {x["nombre"]: x["cumplimiento"] for x in p["por_habito"]}
    assert por_nombre == {"Caminar": 33.33, "Leer": 0}


def test_n_por_semana() -> None:
    h = habito(frecuencia_tipo="n_por_semana", veces_semana=3)
    domingo = LUNES + timedelta(days=6)
    datos = DatosProgreso([h], cumplidos(h, LUNES, LUNES + timedelta(days=2)), None)
    p = calcular("semana", domingo, datos)
    # sin días fijos: solo cuentan como programados los días con registro
    assert [d["programados"] for d in p["por_dia"]] == [1, 0, 1, 0, 0, 0, 0]
    assert p["cumplimiento"] == 66.67  # 2 de 3 esperadas


def test_variacion_mejores_rachas_y_metas() -> None:
    a = habito(meta=36.0, meta_inicial=30.0, racha_maxima=12)
    b = habito(nombre="Leer", categoria="Educación", categoria_clave="educacion", racha_maxima=30)
    c = habito(nombre="Correr", meta=20.0, meta_inicial=20.0, racha_maxima=3)
    semana_pasada = [LUNES - timedelta(days=i) for i in range(1, 8)]
    registros = cumplidos(a, *semana_pasada[:7]) + cumplidos(a, LUNES)
    p = calcular("semana", LUNES, DatosProgreso([a, b, c], registros, None))
    assert p["cumplimiento"] == 33.33  # hoy: 1 de 3
    previo = round(100 * 7 / 21, 2)
    assert p["variacion"] == round(33.33 - previo, 2)
    assert [m["categoria_clave"] for m in p["mejores_rachas"]] == ["educacion", "ejercicio"]
    assert p["mejores_rachas"][1]["racha_maxima"] == 12
    assert p["crecimiento_metas"] == round((20 + 0 + 0) / 3, 2)


def test_sin_habitos() -> None:
    p = calcular("mes", LUNES, DatosProgreso([], [], None))
    assert p["cumplimiento"] is None and p["variacion"] is None
    assert p["crecimiento_metas"] is None and p["actividad_semanal"] is None
    assert len(p["por_dia"]) == 30


def test_actividad_semanal_oms() -> None:
    moderado = habito(meta=30.0)
    vigoroso = habito(nombre="Correr", subcategoria_clave="vigoroso", meta=20.0)
    horas = habito(nombre="Bici", meta=1.0, factor_a_base=60.0)  # la meta va en horas
    otro = habito(nombre="Leer", subcategoria_clave="lectura")
    registros = (
        cumplidos(moderado, LUNES, valor=40)
        + cumplidos(moderado, LUNES + timedelta(days=1))  # sin valor: cuenta la meta (30)
        + cumplidos(vigoroso, LUNES, valor=15)
        + cumplidos(horas, LUNES, valor=0.5)
        + cumplidos(moderado, LUNES - timedelta(days=1), valor=99)  # semana pasada: no cuenta
        + [RegistroProgreso(moderado.id, LUNES + timedelta(days=2), False, 50)]  # no cumplido
    )
    p = calcular(
        "semana",
        LUNES + timedelta(days=2),
        DatosProgreso([moderado, vigoroso, horas, otro], registros, OMS),
    )
    a = p["actividad_semanal"]
    assert a["semana"] == "2026-W48"
    assert (a["minutos_moderados"], a["minutos_vigorosos"]) == (100, 15)
    assert a["equivalente_moderado"] == 130  # 1 min vigoroso = 2 moderados
    assert (a["recomendado_desde"], a["recomendado_hasta"]) == (150, 300)


def test_actividad_semanal_sin_aerobicos() -> None:
    leer = habito(subcategoria_clave="lectura")
    assert calcular("semana", LUNES, DatosProgreso([leer], [], OMS))["actividad_semanal"] is None
