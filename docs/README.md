# Documentación

```
docs/
├── api/   openapi.json: el esquema OpenAPI que genera FastAPI (45 rutas, versión 1.16.0)
└── decisiones/   registro de decisiones de diseño: un archivo por decisión (NNN-titulo.md) y su índice
```

Con la API corriendo en local, la misma documentación se ve de forma interactiva en `http://localhost:8000/docs`.
Para volver a generar `openapi.json` (desde `backend/`, sin base de datos):

```bash
PYTHONPATH=src python -c "import json; from dataclasses import fields; from kaizen.api.main import Servicios, construir_app; \
print(json.dumps(construir_app(Servicios(**{f.name: None for f in fields(Servicios)}), None, lambda: True).openapi(), ensure_ascii=False, indent=2))" \
> ../docs/api/openapi.json
```
