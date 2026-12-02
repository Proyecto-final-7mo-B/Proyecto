"""docs/api/openapi.json está al día y las rutas de la API son exactamente las del contrato (§9).

Si cambias una ruta o un esquema, vuelve a generar el archivo:

    cd backend && python -m kaizen.api.openapi > ../docs/api/openapi.json
"""

import json
import re
from pathlib import Path

from kaizen.api.main import PREFIJO
from kaizen.api.openapi import esquema, texto

DOCS = Path(__file__).resolve().parents[3] / "docs" / "api"
RUTA = re.compile(r"\b(GET|POST|PUT|PATCH|DELETE)\s+`?(/[A-Za-z0-9_/{}-]+)")


def _normalizar(metodo: str, ruta: str) -> tuple[str, str]:
    """ "/habitos/{habito_id}" y "/habitos/{id}" son la misma ruta."""
    return metodo.upper(), re.sub(r"\{[^}]*\}", "{}", ruta.rstrip("/"))


def rutas_del_contrato() -> set[tuple[str, str]]:
    """La primera ruta de cada línea del contrato, desde §1 (sin el historial de cambios, que
    también nombra rutas que ya se quitaron, ni la de Patroni que va en la misma fila)."""
    texto_contrato = (DOCS / "CONTRATO_API.md").read_text(encoding="utf-8")
    cuerpo = texto_contrato[texto_contrato.index("\n## ") :]
    rutas = set()
    for linea in cuerpo.splitlines():
        if m := RUTA.search(linea):
            rutas.add(_normalizar(m[1], m[2]))
    return rutas


def rutas_de_la_api() -> set[tuple[str, str]]:
    return {
        _normalizar(metodo, ruta.removeprefix(PREFIJO))
        for ruta, metodos in esquema()["paths"].items()
        for metodo in metodos
    }


def test_las_rutas_son_las_del_contrato() -> None:
    contrato, api = rutas_del_contrato(), rutas_de_la_api()
    assert contrato - api == set(), "rutas del contrato que la API no tiene"
    assert api - contrato == set(), "rutas de la API que no están en el contrato"
    assert len(api) >= 53


def test_openapi_json_esta_al_dia() -> None:
    guardado = (DOCS / "openapi.json").read_text(encoding="utf-8")
    assert guardado == texto(), (
        "docs/api/openapi.json no coincide con la API: "
        "cd backend && python -m kaizen.api.openapi > ../docs/api/openapi.json"
    )
    assert json.loads(guardado)["info"]["title"] == "Kaizen API"
