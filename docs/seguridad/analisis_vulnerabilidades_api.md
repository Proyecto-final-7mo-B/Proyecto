# Análisis de vulnerabilidades de la API (OWASP ZAP y sqlmap)

- **Fecha:** 1-dic-2026 · **Responsable:** Jesus Angel Vazquez Sanchez (backend)
- **Versión analizada:** API 1.17.0, `main` (4f8d228) más la rama `feature/api-admin-cluster`
- **Herramientas:** OWASP ZAP 2.16.1 (escaneo activo con el *Automation Framework*) y sqlmap 1.10.11

## 1. Alcance y entorno

| Qué | Cómo |
|---|---|
| Objetivo | Las **53 rutas** del contrato v1.11, importadas a ZAP desde `docs/api/openapi.json` |
| Dónde | Una copia **local** de la API (uvicorn) contra una **copia desechable** de la base (`kaizen_tmp`, creada con `CREATE DATABASE … TEMPLATE kaizen`). No se escaneó producción: el escaneo activo manda miles de peticiones, dispararía Suricata y el límite de peticiones de Nginx, y escribe datos de prueba |
| Usuarios | Dos tokens de acceso del entorno local: `demo@kaizen.test` (rol usuario) y `admin@kaizen.test` (rol admin). Cada escaneo se corrió con uno |
| Parámetros de ruta | Se pusieron ids reales del usuario demo (hábito, cápsula, sugerencia, categoría…) para que las pruebas lleguen hasta la base y no se queden en un 404 |
| Fuera del alcance | Nginx (HSTS, CSP y límite de peticiones están en la configuración de nodo1, documentada por Jael en `infraestructura/08_nginx_https`), la app y la base |

## 2. OWASP ZAP

### Primer escaneo (rol usuario): 3 hallazgos

| # | Alerta de ZAP | Riesgo | Qué pasaba en realidad | Corrección |
|---|---|---|---|---|
| Z1 | *Application Error Disclosure* (CWE-550) en `GET /logros` | Bajo | Durante el escaneo, ZAP borró un hábito (`DELETE /habitos/{id}`). Los logros ganados se quedan (contrato §6.4), pero su hábito ya no existe: la respuesta llevaba `habito.nombre = null`, no cumplía el esquema y **`/logros` respondía 500 para ese usuario cada vez**. Era un error real de funcionamiento, no solo de seguridad. La respuesta 500 no mostraba la traza (solo `id_peticion`) | `habito` es `null` cuando el hábito ya no existe (`repositorio_logros.py`). Prueba: `test_mapeo_logros.py` |
| Z2 | (encontrado en la bitácora del servidor durante el escaneo) 500 al mandar un texto con el carácter NUL (`\u0000`), p. ej. `PATCH /cuenta {"nombre": "Demo\u0000x"}` | Bajo | psycopg no puede mandar ese carácter a PostgreSQL y lanza `DataError` sin SQLSTATE, que la API trataba como error interno | `DataError` sin SQLSTATE se traduce a **422 `validacion`** para todas las rutas (`postgres/errores.py`). Prueba: `test_errores_pg.py` |
| Z3 | *X-Content-Type-Options Header Missing* (CWE-693), 10 rutas | Bajo | En producción la pone Nginx, pero la API no la mandaba por sí misma | Middleware que agrega `X-Content-Type-Options: nosniff` a **todas** las respuestas (`api/main.py`). Prueba: `test_nosniff_en_todas_las_respuestas` |

### Después de corregir (rol usuario y rol admin): 0 hallazgos de riesgo bajo o mayor

| Alerta que queda | Riesgo | Decisión |
|---|---|---|
| *Information Disclosure – Sensitive Information in URL* (CWE-598): `GET /admin/usuarios?email=…` | Informativo | **Riesgo aceptado.** Es la búsqueda exacta por correo que pide el contrato (§6.10). Solo la usa un admin, va por HTTPS y la API no guarda el correo: lo convierte en HMAC antes de buscarlo. Mejora posible: pasar la búsqueda a `POST` para que el correo no quede en la bitácora de acceso de Nginx |
| *User Agent Fuzzer* | Informativo | No es un hallazgo: ZAP solo informa que probó otros `User-Agent` y la API respondió igual |

Tampoco hubo ningún error interno (500) en la bitácora del servidor durante los dos escaneos finales.

## 3. sqlmap

`--level 3 --risk 2`, con el token del rol que corresponde, en 15 puntos de entrada, incluidos el cuerpo JSON, los parámetros de consulta y los de ruta:

| # | Punto de entrada | Resultado |
|---|---|---|
| 1 | `POST /auth/login` (`email`, `contrasena`) | No inyectable |
| 2 | `POST /auth/recuperar` (`email`) | No inyectable |
| 3 | `GET /habitos?fecha=` | No inyectable |
| 4 | `GET /habitos/{habito_id}` | No inyectable |
| 5 | `GET /habitos/{id}/registros?desde=&hasta=` | No inyectable (sqlmap sospechó un UNION de 7 columnas, pero al comprobarlo lo descartó) |
| 6 | `GET /habitos/{id}/protegidos?desde=&hasta=` | No inyectable |
| 7 | `GET /senales?desde=&hasta=` | No inyectable |
| 8 | `GET /progreso?periodo=&fecha=` | No inyectable |
| 9 | `GET /capsulas?estado=` | No inyectable |
| 10 | `GET /laboratorio/perspectivas?semana=` | No inyectable |
| 11 | `POST /habitos/evaluar` (`subcategoria_id`, `unidad`) | No inyectable |
| 12 | `POST /registros` (`habito_id`, `fecha`) | No inyectable |
| 13 | `GET /admin/usuarios?region=&rol=&email=` | No inyectable |
| 14 | `POST /admin/categorias` (`nombre`) | No inyectable |
| 15 | `PATCH /admin/usuarios/{id}` (`motivo`) | No inyectable |

Por qué no hay inyección:

- **Pydantic** valida tipos y formatos antes de llegar a la base (UUID, fechas, enumeraciones): la mayoría de las cargas de sqlmap reciben 422.
- **Todas las consultas son texto fijo con parámetros de psycopg**: ningún valor se concatena. bandit (S608) lo revisa en cada PR.
- La base es una segunda barrera: el usuario `kaizen_api` no es dueño de las tablas, la RLS solo deja ver las filas del usuario, y las escrituras de admin pasan por procedimientos que vuelven a revisar el rol (KZ010).

## 4. Resumen

| | Antes | Después |
|---|---|---|
| Hallazgos de riesgo bajo o mayor (ZAP) | 3 | **0** |
| Inyección SQL (sqlmap, 15 puntos) | 0 | 0 |
| Errores 500 durante el escaneo | Sí (`/logros`, texto con NUL) | **No** |
| Pruebas automáticas | 483 | **488** (+5 que vigilan estas correcciones) |

## 5. Cómo repetirlo

1. Levantar la API local contra una copia de la base: `CREATE DATABASE kaizen_tmp TEMPLATE kaizen`.
2. ZAP: plan del *Automation Framework* con los trabajos `replacer` (cabecera `Authorization`), `openapi` (`docs/api/openapi.json`), `activeScan` y `report`, ejecutado con `zap.sh -cmd -autorun plan.yaml`, una vez con el token del rol usuario y otra con el de admin.
3. sqlmap: `sqlmap -u <url> --data '<json con *>' --headers "Authorization: Bearer …" --batch --level 3 --risk 2 --ignore-code=401,403,404,409,422,429`.
4. Borrar la copia de la base al terminar.

> Nunca correr el escaneo activo contra producción sin avisar a Jael: dispara Suricata y el límite de peticiones, y escribe datos.
