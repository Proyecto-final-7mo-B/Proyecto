"""Limpieza (cada regla) y la expansión por día (la racha de cada día = la de CalculadoraRacha)."""

from datetime import UTC, date, datetime, timedelta

import pandas as pd
from hypothesis import given, settings
from hypothesis import strategies as st

from kaizen.dominio.reglas.frecuencia import Diaria, DiasSemana, NPorSemana
from kaizen.dominio.reglas.rachas import CalculadoraRacha
from kaizen.etl.dias import expandir, frecuencia_de
from kaizen.etl.limpieza import Contexto, Limpiador, ReglaCumplido

HOY = date(2026, 11, 25)
CREADO = date(2026, 11, 1)


def ctx() -> Contexto:
    return Contexto(hoy=HOY, creacion_por_habito={"h1": CREADO}, meta_por_habito={"h1": 30.0})


def registro(
    fecha: object, cumplido: object = True, valor: float | None = 30.0, minuto: int = 0
) -> dict:
    return {
        "habito_id": "h1",
        "usuario_id": "u1",
        "fecha": fecha,
        "cumplido": cumplido,
        "valor": valor,
        "origen": "manual",
        "registrado_en": datetime(2026, 11, 10, 12, minuto, tzinfo=UTC),
    }


def test_cada_regla_manda_a_cuarentena_lo_que_le_toca() -> None:
    registros = pd.DataFrame(
        [
            registro(date(2026, 11, 10), True, minuto=1),
            registro(date(2026, 11, 10), False, minuto=5),  # duplicado: gana el más reciente
            registro(date(2026, 12, 9)),  # futuro
            registro(date(2026, 10, 1)),  # antes de crear el hábito
            registro("no es fecha"),
            registro(date(2026, 11, 11), None),  # cumplido nulo
            registro(date(2026, 11, 12), "quizá"),  # tipo inconsistente
            registro(date(2026, 11, 13), "sí"),
            registro(date(2026, 11, 14), "0"),
            registro(date(2026, 11, 15), True, valor=999.0),  # atípico: > 10 × 30
            {**registro(date(2026, 11, 16)), "habito_id": "fantasma"},
        ]
    )
    senales = pd.DataFrame(
        [
            {"usuario_id": "u1", "fecha": date(2026, 11, 10), "animo": 4, "energia": 3},
            {"usuario_id": "u1", "fecha": date(2026, 11, 11), "animo": 6, "energia": 3},
            {"usuario_id": "u1", "fecha": date(2026, 11, 12), "animo": None, "energia": 3},
        ]
    )
    r = Limpiador().limpiar(registros, senales, ctx())
    assert r.por_regla == {
        "habito-inexistente": 1,
        "fecha-fuera-de-rango": 3,
        "cumplido-invalido": 2,
        "duplicado": 1,
        "atipico": 1,
        "usuario-inexistente": 0,
        "senal-fuera-de-dominio": 2,
    }
    assert len(r.registros) == 4
    dia10 = r.registros[r.registros["fecha"] == date(2026, 11, 10)].iloc[0]
    assert not dia10["cumplido"], "se conserva el registro más reciente"
    assert r.registros.set_index("fecha").loc[date(2026, 11, 13), "cumplido"]
    assert not r.registros.set_index("fecha").loc[date(2026, 11, 14), "cumplido"]
    atipico = r.registros.set_index("fecha").loc[date(2026, 11, 15)]
    assert atipico["valor"] == 300.0 and atipico["atipico"]
    assert len(r.senales) == 1
    assert "usuario_id" not in r.cuarentena.columns and "habito_id" not in r.cuarentena.columns
    assert set(r.cuarentena["motivo"]) >= {
        "duplicado",
        "fecha-fuera-de-rango",
        "senal-fuera-de-dominio",
    }


def test_limpieza_sin_nada_que_rechazar() -> None:
    r = Limpiador().limpiar(
        pd.DataFrame([registro(date(2026, 11, 3))]),
        pd.DataFrame(columns=["usuario_id", "fecha", "animo", "energia"]),
        ctx(),
    )
    assert r.cuarentena.empty and r.atipicos == 0 and len(r.registros) == 1


def test_normalizar_cumplido() -> None:
    for valor, esperado in [
        (True, True),
        ("x", True),
        ("SI", True),
        ("no", False),
        ("", None),
        (None, None),
        (float("nan"), None),
        (2, None),
    ]:
        assert ReglaCumplido.normalizar(valor) is esperado


def test_frecuencia_de_las_columnas_de_la_base() -> None:
    assert isinstance(frecuencia_de("diaria", None, None), Diaria)
    assert isinstance(frecuencia_de("dias_semana", 31, None), DiasSemana)
    assert isinstance(frecuencia_de("n_por_semana", None, 3), NPorSemana)


def _habito(
    tipo: str = "diaria", dias: int | None = None, veces: int | None = None
) -> pd.DataFrame:
    return pd.DataFrame(
        [
            {
                "habito_id": "h1",
                "usuario_id": "u1",
                "region": "LATAM",
                "categoria_id": "c",
                "subcategoria_id": "s",
                "frecuencia_tipo": tipo,
                "dias_semana": dias,
                "veces_semana": veces,
                "meta": 30.0,
                "unidad": "min",
                "creado": CREADO,
                "activo": True,
                "prioridad": 2,
            }
        ]
    )


VACIO_NIVELES = pd.DataFrame(columns=["habito_id", "nivel", "meta", "vigente_desde"])
VACIO_CAPS = pd.DataFrame(
    columns=["habito_id", "usuario_id", "racha_objetivo", "estado", "creada", "abierta"]
)


@settings(max_examples=60, deadline=None)
@given(
    historial=st.lists(st.sampled_from([True, False, None]), min_size=1, max_size=24),
    tipo=st.sampled_from(["diaria", "dias_semana", "n_por_semana"]),
)
def test_la_racha_de_cada_dia_es_la_de_la_calculadora(historial: list, tipo: str) -> None:
    hoy = CREADO + timedelta(days=len(historial) - 1)
    registros = pd.DataFrame(
        [registro(CREADO + timedelta(days=i), v) for i, v in enumerate(historial) if v is not None],
        columns=list(registro(CREADO).keys()),
    )
    habito = _habito(
        tipo, 21 if tipo == "dias_semana" else None, 3 if tipo == "n_por_semana" else None
    )
    dias = expandir(habito, registros, VACIO_NIVELES, VACIO_CAPS, hoy)
    frecuencia = frecuencia_de(tipo, 21, 3)
    calc = CalculadoraRacha()
    for fila in dias.itertuples():
        hist = {
            CREADO + timedelta(days=i): v
            for i, v in enumerate(historial)
            if v is not None and CREADO + timedelta(days=i) <= fila.fecha
        }
        esperada = calc.calcular(frecuencia, hist, hasta=fila.fecha) if hist else None
        assert fila.racha == (esperada.actual if esperada else 0), fila.fecha


def test_dia_por_dia_nivel_capsula_protector_y_hora() -> None:
    # lunes 2 al domingo 8: cumple, cumple, falla (protegido), cumple, sin registro (rompe)
    registros = pd.DataFrame(
        [registro(date(2026, 11, d), v) for d, v in [(2, True), (3, True), (4, False), (5, True)]]
        + [{**registro(date(2026, 11, 7)), "origen": "offline"}]
    )
    niveles = pd.DataFrame(
        [("h1", 1, 25.0, CREADO), ("h1", 2, 30.0, date(2026, 11, 4))], columns=VACIO_NIVELES.columns
    )
    caps = pd.DataFrame(
        [("h1", "u1", 7, "abierta", date(2026, 11, 3), date(2026, 11, 5))],
        columns=VACIO_CAPS.columns,
    )
    dias = expandir(_habito(), registros, niveles, caps, date(2026, 11, 7)).set_index("fecha")
    assert list(dias.loc[date(2026, 11, 2) :, "racha"]) == [1, 2, 2, 3, 0, 1]
    assert dias.loc[date(2026, 11, 4), "protegido"]
    assert dias.loc[date(2026, 11, 3), "nivel"] == 1 and dias.loc[date(2026, 11, 4), "nivel"] == 2
    assert pd.isna(dias.loc[date(2026, 11, 2), "capsula_objetivo"])
    assert (
        dias.loc[date(2026, 11, 4), "capsula_objetivo"] == 7
        and not dias.loc[date(2026, 11, 4), "capsula_abierta"]
    )
    assert dias.loc[date(2026, 11, 5), "capsula_abierta"]
    assert dias.loc[date(2026, 11, 2), "hora"] == 12
    assert pd.isna(dias.loc[date(2026, 11, 7), "hora"]), "sin conexión: la hora es la del envío"
    assert list(dias.loc[date(2026, 11, 2) :, "cumplidos_acum"]) == [1, 2, 2, 3, 3, 4]
    assert dias.loc[date(2026, 11, 7), "dias_desde_creacion"] == 6


def test_habitos_inactivos_no_se_expanden() -> None:
    h = _habito().assign(activo=False)
    assert expandir(
        h, pd.DataFrame(columns=list(registro(CREADO).keys())), VACIO_NIVELES, VACIO_CAPS, HOY
    ).empty
