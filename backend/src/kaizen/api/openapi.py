"""Genera docs/api/openapi.json desde FastAPI (contrato §9).

    cd backend && python -m kaizen.api.openapi > ../docs/api/openapi.json

No necesita base de datos ni llaves: solo arma las rutas. La prueba
tests/api/test_openapi.py revisa que el archivo del repositorio esté al día y que las rutas
sean exactamente las del contrato (docs/api/CONTRATO_API.md).
"""

import json
import sys
from dataclasses import fields
from typing import Any, cast

from kaizen.api.main import Servicios, construir_app
from kaizen.infraestructura.seguridad.tokens import EmisorTokens


def esquema() -> dict[str, Any]:
    """El OpenAPI de la app. Los servicios no se usan para describir las rutas."""
    vacios = Servicios(**{c.name: cast(Any, None) for c in fields(Servicios)})
    app = construir_app(vacios, cast(EmisorTokens, None), revisar_base=bool)
    return app.openapi()


def texto() -> str:
    """El JSON tal como se guarda en el repositorio (estable: llaves ordenadas)."""
    return json.dumps(esquema(), ensure_ascii=False, indent=2, sort_keys=True) + "\n"


if __name__ == "__main__":  # pragma: no cover
    sys.stdout.write(texto())
