# Decisión 026: Gráficas de los indicadores con Matplotlib en el servidor

- **Estado:** Vigente · 30-nov-2026 (contrato v1.11)
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

Los lineamientos piden al menos tres gráficas con Matplotlib con datos del sistema. La app dibujaba los indicadores con fl_chart, con lo que había dos versiones de la misma gráfica.

## Alternativas consideradas

- Dejar fl_chart en la app y Matplotlib solo en el reporte: dos fuentes de verdad visual.

## Decisión

Una clase base `GraficaBase` (método plantilla) con seis subclases. El ETL guarda los PNG y la API los entrega (`GET /admin/analitica/graficas/{I1…I8}`); la pantalla Indicadores muestra solo esas imágenes.

## Consecuencias

- Una sola implementación de cada gráfica, con los colores de la app y la leyenda "datos sintéticos".
