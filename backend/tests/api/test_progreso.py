"""GET /progreso con el repositorio falso."""

import uuid
from datetime import date, timedelta

from fastapi.testclient import TestClient

from conftest import RepoProgresoFalso
from kaizen.dominio.reglas.progreso import DatosProgreso, HabitoProgreso, RegistroProgreso

HOY = date.today()


def test_progreso_semana(
    cliente: TestClient, cabeceras: dict[str, str], repo_progreso: RepoProgresoFalso
) -> None:
    h = HabitoProgreso(
        uuid.uuid4(), "Caminar", "Ejercicio", "ejercicio", "aerobico_moderado", "diaria",
        None, None, HOY - timedelta(days=30), 30.0, 30.0, 4, 1.0,
    )  # fmt: skip
    repo_progreso.datos_falsos = DatosProgreso([h], [RegistroProgreso(h.id, HOY, True, 30)], None)
    r = cliente.get("/api/v1/progreso", params={"fecha": str(HOY)}, headers=cabeceras)
    assert r.status_code == 200, r.text
    p = r.json()
    assert p["periodo"] == "semana" and len(p["por_dia"]) == 7
    assert date.fromisoformat(p["desde"]).weekday() == 0  # de lunes...
    assert date.fromisoformat(p["hasta"]).weekday() == 6  # ...a domingo
    assert p["actividad_semanal"]["minutos_moderados"] == 30
    # pidió los registros desde la semana anterior (para la variación)
    desde, _ = repo_progreso.pedidos[0]
    assert desde == date.fromisoformat(p["desde"]) - timedelta(days=7)


def test_progreso_mes_y_anio(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    for periodo in ("mes", "anio"):
        r = cliente.get("/api/v1/progreso", params={"periodo": periodo}, headers=cabeceras)
        assert r.status_code == 200
        assert r.json()["periodo"] == periodo
        assert r.json()["habitos_activos"] == 0


def test_progreso_valida(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    r = cliente.get("/api/v1/progreso", params={"periodo": "dia"}, headers=cabeceras)
    assert r.status_code == 422
    lejos = str(HOY - timedelta(days=10))
    r = cliente.get("/api/v1/progreso", params={"fecha": lejos}, headers=cabeceras)
    assert r.json()["type"].endswith("/fecha-fuera-de-rango")
    assert cliente.get("/api/v1/progreso").status_code == 401
