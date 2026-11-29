"""ETL de analítica (HomeLab): réplica de PostgreSQL → limpieza → seudónimos → MongoDB →
indicadores y gráficas.

Corre como `python -m kaizen.etl` dentro del contenedor `kaizen-etl` del HomeLab, al encender y cada
3 horas (temporizador de systemd). Cada corrida recalcula todo en memoria (los datos caben de sobra)
y escribe en MongoDB:

- `resumen_diario`: un documento por usuario y día (seudónimo, sin nombres ni ids).
- `metricas_globales`: agregados por región y día (solo grupos de 5 usuarios o más).
- `perspectivas_semanales`: el Laboratorio de cada usuario con señales.
- `referencias`: copia del catálogo científico.
- `indicadores`: I1–I8, un documento por indicador.
- `panel_admin`: todo lo que devuelve `GET /admin/analitica` en un solo documento.
- `etl_control`: estado de la última corrida.

Además, en la carpeta de salidas: las gráficas de Matplotlib (PNG) para el reporte técnico, los
exportes en JSON y CSV (`exportes/`), el reporte de calidad y la cuarentena. Lee registros y señales
importados en CSV o JSON de `entrada/` (ver `archivos.py`; todo con administradores de contexto).
"""
