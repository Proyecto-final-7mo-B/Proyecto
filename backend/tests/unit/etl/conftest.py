"""Un mundo pequeño y conocido para probar el ETL: 6 usuarios, 3 categorías y 70 días de historia.

Tiene un efecto plantado (verdad conocida): los días que la usuaria 0 cumple Ejercicio su energía
es 2 puntos mayor; Lectura no cambia nada. El Laboratorio debe encontrar uno y no el otro.
"""

import uuid
from datetime import UTC, date, datetime, timedelta

import pandas as pd
import pytest
from memoria import vacios

from kaizen.etl.extraccion import DatosOrigen

HOY = date(2026, 11, 25)  # miércoles
INICIO = HOY - timedelta(days=69)


def uid(n: int) -> str:
    return str(uuid.UUID(int=n))


CAT = {"ejercicio": uid(900), "educacion": uid(901), "finanzas": uid(902)}
SUB = {"aerobico_moderado": uid(910), "lectura": uid(911), "ahorro": uid(912)}


@pytest.fixture
def origen() -> DatosOrigen:
    t = vacios()
    t["categorias"] = pd.DataFrame(
        [
            (CAT["ejercicio"], "ejercicio", "Ejercicio", 1),
            (CAT["educacion"], "educacion", "Educación", 3),
            (CAT["finanzas"], "finanzas", "Finanzas", 5),
        ],
        columns=t["categorias"].columns,
    )
    t["subcategorias"] = pd.DataFrame(
        [
            (
                SUB["aerobico_moderado"],
                "aerobico_moderado",
                "Aeróbico moderado",
                "aumentar",
                CAT["ejercicio"],
            ),
            (SUB["lectura"], "lectura", "Lectura", "aumentar", CAT["educacion"]),
            (SUB["ahorro"], "ahorro", "Ahorro", "aumentar", CAT["finanzas"]),
        ],
        columns=t["subcategorias"].columns,
    )
    t["unidades"] = pd.DataFrame(
        [
            (SUB["aerobico_moderado"], "min", 1.0),
            (SUB["aerobico_moderado"], "h", 60.0),
            (SUB["lectura"], "min", 1.0),
        ],
        columns=t["unidades"].columns,
    )
    t["referencias"] = pd.DataFrame(
        [
            (
                "aerobico_moderado",
                "Aeróbico moderado",
                "aumentar",
                "ejercicio",
                "semana",
                "min",
                150.0,
                300.0,
                600.0,
                None,
                "OMS 2020: 150–300 min/semana",
                "F11, F12",
                "https://doi.org/x",
                "alta",
                None,
            ),
            (
                "lectura",
                "Lectura",
                "aumentar",
                "educacion",
                "semana",
                "min",
                210.0,
                420.0,
                None,
                None,
                "Bavishi 2016",
                "F28",
                "https://doi.org/y",
                "media",
                None,
            ),
        ],
        columns=t["referencias"].columns,
    )
    regiones = ["MX-NORTE", "MX-NORTE", "MX-CENTRO-SUR", "MX-CENTRO-SUR", "LATAM", "LATAM"]
    t["usuarios"] = pd.DataFrame(
        [(uid(i), regiones[i], INICIO) for i in range(6)], columns=t["usuarios"].columns
    )
    habitos, registros, senales = [], [], []
    for i in range(6):
        u = uid(i)
        h_ej, h_lec = uid(100 + i), uid(200 + i)
        habitos.append(
            (
                h_ej,
                u,
                regiones[i],
                CAT["ejercicio"],
                SUB["aerobico_moderado"],
                "diaria",
                None,
                None,
                30.0,
                "min",
                INICIO,
                True,
                1,
            )
        )
        habitos.append(
            (
                h_lec,
                u,
                regiones[i],
                CAT["educacion"],
                SUB["lectura"],
                "dias_semana",
                31,
                None,
                20.0,
                "min",
                INICIO,
                True,
                2,
            )
        )
        for d in range(70):
            dia = INICIO + timedelta(days=d)
            ejercicio = (d + i) % 3 != 0  # 2 de cada 3 días
            lectura = d % 2 == 0
            hora = 7 if i % 2 == 0 else 21  # UTC: 1:00 o 15:00 en México
            registros.append(
                (
                    h_ej,
                    u,
                    dia,
                    ejercicio,
                    30.0 if ejercicio else None,
                    "rapido",
                    datetime(dia.year, dia.month, dia.day, hora, 5, tzinfo=UTC),
                )
            )
            if dia.weekday() < 5:
                registros.append(
                    (
                        h_lec,
                        u,
                        dia,
                        lectura,
                        20.0 if lectura else None,
                        "manual",
                        datetime(dia.year, dia.month, dia.day, 3, 0, tzinfo=UTC),
                    )
                )
            if i == 0:
                senales.append((u, dia, 3, 5 if ejercicio else 3))
            elif i in (1, 2, 3, 4):
                senales.append((u, dia, 3, 3))
    t["habitos"] = pd.DataFrame(habitos, columns=t["habitos"].columns)
    t["registros"] = pd.DataFrame(registros, columns=t["registros"].columns)
    t["senales"] = pd.DataFrame(senales, columns=t["senales"].columns)
    t["rachas"] = pd.DataFrame([(h[0], 2, 9) for h in habitos], columns=t["rachas"].columns)
    t["niveles"] = pd.DataFrame(
        [(uid(100), 1, 25.0, INICIO), (uid(100), 2, 30.0, INICIO + timedelta(days=30))],
        columns=t["niveles"].columns,
    )
    t["capsulas"] = pd.DataFrame(
        [(uid(100 + i), uid(i), 7, "sellada", INICIO + timedelta(days=10), None) for i in range(6)],
        columns=t["capsulas"].columns,
    )
    t["sugerencias"] = pd.DataFrame(
        [
            (uid(100 + i), "subir", "cumplimiento_alto", "aceptada", INICIO + timedelta(days=30))
            for i in range(6)
        ],
        columns=t["sugerencias"].columns,
    )
    t["logros"] = pd.DataFrame(
        [(uid(i), "racha_7", INICIO + timedelta(days=8)) for i in range(6)],
        columns=t["logros"].columns,
    )
    t["evidencia"] = pd.DataFrame(
        [(h[0], "optimo" if h[3] == CAT["ejercicio"] else "bajo") for h in habitos],
        columns=t["evidencia"].columns,
    )
    return DatosOrigen(**t)
