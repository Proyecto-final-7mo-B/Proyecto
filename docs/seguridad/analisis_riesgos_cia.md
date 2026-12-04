# Análisis de riesgos CIA

- **Fecha:** 3-dic-2026 · **Responsable:** Jesus Angel Vazquez Sanchez · **Revisión:** en el PR, por otro integrante
- **Alcance:** el sistema Kaizen como está desplegado en la entrega final. Incluye la app (Android, Windows, Linux y
  web), la API en nodo1, el clúster de PostgreSQL con Patroni y etcd en nodo1-3, el HomeLab (MongoDB, ETL,
  monitoreo, respaldos, bitácoras y plan B), la red WireGuard, el repositorio y el uso de IA en el desarrollo.

## 1. Método

Cada riesgo se evalúa contra los tres principios:

- **C, confidencialidad:** que solo quien debe vea los datos.
- **I, integridad:** que nadie los cambie sin permiso y que no se corrompan.
- **D, disponibilidad:** que el sistema responda cuando se necesita.

| | 1 | 2 | 3 |
|---|---|---|---|
| **Probabilidad (P)** | Rara: requiere varias fallas juntas o un atacante con acceso interno | Posible: ya pasó en proyectos parecidos o depende de un descuido | Probable: es un ataque automatizado común en Internet o ya nos pasó |
| **Impacto (I)** | Bajo: molestia, sin datos expuestos ni perdidos | Medio: se afecta a un usuario o un servicio por horas | Alto: datos de muchos usuarios expuestos o perdidos, o el sistema caído |

**Riesgo = P × I:** 1-2 **bajo**, 3-4 **medio**, 6-9 **alto**. Se calcula dos veces: el riesgo **inherente** (sin
defensas) y el **residual** (con las defensas que ya están desplegadas). El tratamiento es *mitigar*, *aceptar*
o *transferir*.

## 2. Activos

| # | Activo | Dónde vive | C | I | D | Por qué importa |
|---|---|---|---|---|---|---|
| A1 | Cuentas de usuario (correo, contraseña, rol, región) | PostgreSQL | Alta | Alta | Media | El correo es dato personal; la contraseña da acceso a todo lo demás |
| A2 | Hábitos, registros, rachas y logros | PostgreSQL y copia local en la app (drift) | Media | Alta | Alta | Es el corazón de la app: perder una racha rompe la motivación del usuario |
| A3 | Señales de ánimo y energía (Laboratorio) | PostgreSQL | **Alta** | Media | Baja | Dato sensible de bienestar; solo con consentimiento |
| A4 | Mensajes de las cápsulas (y su foto) | PostgreSQL cifrado con AES-GCM; la foto solo en el teléfono | **Alta** | Alta | Baja | Mensaje privado del usuario a su yo futuro |
| A5 | Base analítica (indicadores seudonimizados) | MongoDB en el HomeLab | Media | Media | Baja | Alimenta el panel de admin; sin datos personales directos |
| A6 | Secretos: llaves JWT, llave HMAC del correo, llave de cifrado de cápsulas, contraseñas de la base y SMTP | `/etc/kaizen/api.env` (root 600) y `/etc/patroni_env.conf` | **Alta** | Alta | Alta | Con ellos se falsifican sesiones o se descifran datos |
| A7 | CA interna y certificados | Llave de la CA fuera de línea (laptop cifrada + USB); certificados en cada nodo | **Alta** | **Alta** | Media | Quien tenga la llave de la CA puede hacerse pasar por cualquier servicio interno |
| A8 | Respaldos (pgBackRest) y WAL | HomeLab, cifrados en el origen | Alta | **Alta** | Alta | La última línea de defensa ante pérdida de datos |
| A9 | Bitácoras (sistema, SSH, auditd, pgAudit, Suricata, Nginx) | HomeLab, 90 días | Media | **Alta** | Media | Evidencia para investigar un incidente |
| A10 | Servidores: nodo1, nodo2, nodo3 (Azure) y HomeLab | Azure North Central US y casa | — | Alta | **Alta** | Sin ellos no hay servicio |
| A11 | Código fuente, CI y contrato de la API | GitHub (`main` protegida) | Baja | **Alta** | Media | Un cambio malicioso llega a producción |
| A12 | Bitácora de uso de IA y documentación | Repositorio | Baja | Media | Baja | Evidencia académica y de responsabilidad |

## 3. Matriz de riesgos

Las defensas enlazan a la carpeta de `infraestructura/` o a la decisión (`docs/decisiones/`) donde se documentan.

### 3.1 Confidencialidad

| # | Amenaza | Vulnerabilidad | Activos | P×I inherente | Defensas desplegadas | P×I residual | Tratamiento |
|---|---|---|---|---|---|---|---|
| R1 | Robo de contraseñas por fuerza bruta o *credential stuffing* contra `/auth/login` | Login expuesto en Internet; usuarios que reusan contraseñas | A1-A4 | 3×3 = **9** | Contraseña de 18-128 caracteres que rechaza las comunes, guardada con Argon2id ([031](../decisiones/031-politica-de-contrasenas.md)); bloqueo de la cuenta tras intentos fallidos (429); Nginx limita `/auth` a 5 por minuto por IP ([08](../../infraestructura/08_nginx_https/)); Fail2ban sobre los excesos de límite ([10](../../infraestructura/10_endurecimiento/)) | 1×3 = **3** | Mitigar |
| R2 | Robo o reúso de un token de sesión | Un token filtrado sirve hasta que vence | A1-A4 | 2×3 = **6** | Token de acceso de 15 min firmado con Ed25519; renovación que rota por familia y revoca toda la familia si se reúsa un token viejo ([012](../decisiones/012-jwt-eddsa.md)); en la web el token de renovación solo vive en memoria; en el teléfono va en `flutter_secure_storage`; HTTPS con HSTS | 1×3 = **3** | Mitigar |
| R3 | Un usuario lee los datos de otro (IDOR, *broken access control*) | Rutas con ids en la URL (`/habitos/{id}`, `/capsulas/{id}`…) | A2-A4 | 2×3 = **6** | La API filtra por el dueño del token **y** la base aplica Row-Level Security con el usuario de la transacción ([007](../decisiones/007-rls.md)); los procedimientos de admin vuelven a revisar el rol; pruebas que piden recursos ajenos y esperan 404 | 1×3 = **3** | Mitigar |
| R4 | Inyección SQL | Parámetros que llegan a consultas | A1-A6 | 2×3 = **6** | Consultas con parámetros de psycopg, sin concatenar ([008](../decisiones/008-db-api-psycopg-sin-orm.md)); Pydantic valida tipos antes; bandit en cada PR; sqlmap en 15 puntos de entrada sin hallazgos ([análisis de vulnerabilidades](analisis_vulnerabilidades_api.md)) | 1×3 = **3** | Mitigar |
| R5 | Intercepción del tráfico (público o interno) | Datos en tránsito por Internet y entre la nube y el HomeLab | A1-A6 | 2×3 = **6** | TLS 1.2/1.3 solo con cifrados AEAD en Nginx ([08](../../infraestructura/08_nginx_https/)); todo el tráfico interno va por WireGuard ([01](../../infraestructura/01_red_wireguard/)) y además con mTLS de la CA interna ([03](../../infraestructura/03_pki_certificados/)); captura con tcpdump sin datos en claro; regla propia de Suricata para PostgreSQL sin TLS | 1×3 = **3** | Mitigar |
| R6 | Fuga de secretos (llaves, contraseñas) | Que se suban al repositorio, a un chat o a una captura | A6 | 3×3 = **9** | Ningún secreto en el repositorio: variables `KAIZEN_*` en `api.env` (root 600, lo lee systemd, no el proceso); gitleaks en CI; auditd vigila `/etc/kaizen/` ([10](../../infraestructura/10_endurecimiento/)); regla de la bitácora de IA (ver §4). **Ya pasó una vez** con la contraseña de aplicación de Gmail (registro 52): se pidió rotarla | 2×3 = **6** | Mitigar: rotar todo secreto que se exponga y anotarlo en la bitácora |
| R7 | Lectura de la base de datos fuera de la API | Puertos 5432, 2379 y 8008 accesibles | A1-A6 | 2×3 = **6** | NSG de Azure: solo 80/443 en nodo1 y WireGuard; ufw con denegación por omisión y reglas amarradas a `wg0` ([02](../../infraestructura/02_firewall/)); nmap externo: solo 80/443; Suricata alerta intentos a puertos administrativos (sid 9000001) | 1×3 = **3** | Mitigar |
| R8 | Lectura del contenido de las cápsulas o de los respaldos por quien tenga acceso al disco | Copias de la base y respaldos fuera de Azure | A4, A8 | 2×3 = **6** | Cápsulas cifradas con AES-GCM (AAD = id de la cápsula) y la foto nunca sale del teléfono ([028](../decisiones/028-foto-de-capsula-en-el-telefono.md)); respaldos cifrados con AES-256 en el origen: el HomeLab no conoce la llave ([07](../../infraestructura/07_respaldos_pgbackrest/)) | 1×3 = **3** | Mitigar |
| R9 | Reidentificar usuarios en la analítica | MongoDB guarda datos de comportamiento | A3, A5 | 2×2 = **4** | El ETL lee con un rol sin columnas personales, seudonimiza con HMAC y todo agregado exige al menos 5 usuarios ([025](../decisiones/025-etl-homelab-seudonimo.md)); el correo se busca por HMAC, no se guarda en claro para la búsqueda | 1×2 = **2** | Mitigar |
| R10 | El correo de un usuario queda en bitácoras | `GET /admin/usuarios?email=…` lleva el correo en la URL | A1 | 2×2 = **4** | Solo lo usa un admin, por HTTPS; la bitácora de Nginx no guarda la *query string* ([08](../../infraestructura/08_nginx_https/)) | 1×2 = **2** | Aceptar (mejora posible: pasar la búsqueda a `POST`) |

### 3.2 Integridad

| # | Amenaza | Vulnerabilidad | Activos | P×I inherente | Defensas desplegadas | P×I residual | Tratamiento |
|---|---|---|---|---|---|---|---|
| R11 | Escalada de privilegios: un usuario normal usa funciones de admin | Rutas `/admin/*` en la misma API | A1, A5, A11 | 2×3 = **6** | `exigir_admin` en cada servicio de admin; las escrituras de admin pasan por procedimientos que vuelven a revisar el rol (KZ010); pruebas de 403 sin rol y 401 sin token; escaneo de ZAP con los dos roles | 1×3 = **3** | Mitigar |
| R12 | Datos inválidos o inconsistentes (rachas, registros duplicados, fechas futuras) | Varios clientes escribiendo, incluida la cola sin conexión de la app | A2 | 3×2 = **6** | Las reglas viven en la base (restricciones, triggers y procedimientos, [006](../decisiones/006-invariantes-en-la-base.md)) además de la validación de Pydantic y de la app; errores de la base traducidos a 409/422 | 1×2 = **2** | Mitigar |
| R13 | Toma de un servidor por SSH | SSH es el blanco más atacado en Internet | A10, A6 | 3×3 = **9** | SSH cerrado en el NSG; solo por WireGuard desde la laptop, solo con llave, sin root, 3 intentos; Fail2ban; Lynis 65 → 82 ([10](../../infraestructura/10_endurecimiento/)) | 1×3 = **3** | Mitigar |
| R14 | Un atacante dentro de una VM borra sus huellas o cambia archivos del sistema | Bitácoras y binarios locales | A9, A10 | 2×3 = **6** | rsyslog manda todo al HomeLab al momento, con cola en disco ([11](../../infraestructura/11_bitacoras/)); AIDE revisa la integridad a diario; auditd registra identidad, sudo y secretos | 1×2 = **2** | Mitigar |
| R15 | Respaldo alterado o restauración de un respaldo falso | El repositorio de respaldos está en otro equipo | A8 | 1×3 = **3** | El HomeLab firma con Ed25519 cada manifiesto y la firma se verifica antes de restaurar; el usuario SFTP está encerrado y limitado por IP ([07](../../infraestructura/07_respaldos_pgbackrest/)) | 1×2 = **2** | Mitigar |
| R16 | Suplantar un servicio interno (falso Patroni, falso etcd, falsa réplica) | Servicios que se hablan por la red | A7, A2 | 1×3 = **3** | mTLS con la CA interna; la llave de la CA está fuera de línea y cifrada; cada llave privada se generó en su equipo ([015](../decisiones/015-ca-interna-fuera-de-linea.md)) | 1×3 = **3** | Aceptar: si se pierde la laptop y la USB, hay que crear una CA nueva |
| R17 | Código malicioso o vulnerable llega a producción (incluida una dependencia comprometida) | Varias personas y la IA escriben código | A11 | 2×3 = **6** | `main` protegida: PR con aprobación de otro integrante y CI en verde; ruff, mypy estricto, bandit, pip-audit, gitleaks y pytest con cobertura ≥ 60 %; dependencias de Python fijadas con *hash*; acciones de GitHub fijadas por SHA | 1×3 = **3** | Mitigar |

### 3.3 Disponibilidad

| # | Amenaza | Vulnerabilidad | Activos | P×I inherente | Defensas desplegadas | P×I residual | Tratamiento |
|---|---|---|---|---|---|---|---|
| R18 | Cae el servidor de base de datos primario | Falla de la VM o de PostgreSQL | A2, A10 | 2×3 = **6** | Patroni promueve una réplica en ~25 s; réplica síncrona con `synchronous_mode_strict`: un failover no pierde escrituras confirmadas ([05](../../infraestructura/05_postgresql_patroni/)); el panel `/admin/cluster` muestra el estado | 1×1 = **1** | Mitigar |
| R19 | Cae nodo1 (Nginx y la API solo corren ahí) | Una sola puerta de entrada | A10 | 2×3 = **6** | La app guarda los datos en el teléfono y los sube al volver la conexión ([023](../decisiones/023-drift-y-cola-sin-conexion.md)); systemd reinicia la API; la base sigue en nodo2/3 | 2×2 = **4** | **Aceptar**: una segunda instancia de la API con balanceador cuesta más del crédito disponible |
| R20 | Se pierde la región de Azure completa | Los 3 nodos están en North Central US | A2, A10 | 1×3 = **3** | Plan B: réplica en caliente en el HomeLab que se promueve a mano ([014](../decisiones/014-plan-b-replica-en-caliente.md)); respaldos cifrados + WAL con RPO ≤ 60 s ([07](../../infraestructura/07_respaldos_pgbackrest/)) | 1×2 = **2** | Mitigar |
| R21 | Denegación de servicio (inundación de peticiones) | API pública | A10 | 3×2 = **6** | Límites por IP en Nginx por zona (auth, sesión y resto); Fail2ban; respuesta 429 en JSON | 2×2 = **4** | Mitigar; un ataque volumétrico grande queda fuera de nuestro alcance (se podría transferir a Azure DDoS Protection, que es de pago) |
| R22 | Se acaba el crédito de Azure (US$100 de estudiante) | Las VMs se apagan al terminar el saldo | A10 | 2×3 = **6** | VMs dimensionadas al mínimo; monitoreo del gasto por el responsable de infraestructura; plan B en el HomeLab | 2×2 = **4** | Aceptar hasta las defensas; después se apaga |
| R23 | El HomeLab se apaga (luz, internet de casa) | Un solo equipo físico | A5, A8, A9 | 3×2 = **6** | La app y la API siguen funcionando: el panel muestra los últimos indicadores; WAL y bitácoras se quedan en cola en las VMs y se envían al volver; arranque automático comprobado con reinicios | 2×1 = **2** | Aceptar |
| R24 | Vencen los certificados y se cortan los servicios internos | Certificados de 90 días | A7, A10 | 2×3 = **6** | Prometheus alerta 21 días antes; Let's Encrypt se renueva solo; fechas de renovación documentadas ([03](../../infraestructura/03_pki_certificados/)) | 1×2 = **2** | Mitigar. Las alertas no se envían a ningún canal (no hay Alertmanager): alguien tiene que revisar el tablero |
| R25 | Error de un integrante en producción (borrar datos, mala configuración) | Acceso de administrador | A2, A10 | 2×3 = **6** | Respaldos y restauración probada (11 s); copias de `api.env` antes de cada cambio; scripts que regresan la configuración si la API no arranca; pgAudit registra DDL y roles | 1×2 = **2** | Mitigar |

## 4. La IA como factor de riesgo

Todo el equipo usó asistentes de IA (sobre todo Claude) para escribir código, documentación y configuración. Kaizen
**no usa IA dentro del producto**: ningún dato de los usuarios se manda a un servicio de IA. El riesgo está en el
proceso de desarrollo.

| # | Riesgo | C | I | D | P×I inherente | Controles | P×I residual |
|---|---|---|---|---|---|---|---|
| IA1 | **Fuga de secretos o datos personales al chat** de la IA (pegar un `.env`, una captura o una bitácora) | ✓ | | | 3×3 = **9** | Regla del equipo: nunca pegar contraseñas, llaves, certificados ni datos reales; si pasa, se **rota** el secreto y se anota en la bitácora. Ya ocurrió una vez (registro 52, contraseña de aplicación de Gmail en una captura) y se siguió la regla. Los datos de prueba son sintéticos (`db/sinteticos/`) | 2×3 = **6** |
| IA2 | **Código inseguro o incorrecto** que parece correcto (validaciones que faltan, SQL armado a mano, criptografía mal usada) | | ✓ | | 3×3 = **9** | Ningún cambio entra sin PR revisado por otro integrante; CI con bandit, mypy estricto, pruebas y cobertura; ZAP y sqlmap sobre la API; la criptografía usa bibliotecas conocidas (argon2-cffi, cryptography) con parámetros fijados en las decisiones | 1×3 = **3** |
| IA3 | **Dependencias inventadas o vulnerables** (la IA sugiere un paquete que no existe o una versión con fallas; alguien puede registrar ese nombre falso) | | ✓ | ✓ | 2×3 = **6** | Dependencias fijadas con *hash* (`pip-compile --generate-hashes`); pip-audit en CI; cada biblioteca nueva se discute en el PR | 1×3 = **3** |
| IA4 | **Instrucciones escondidas** en el material que se le da a la IA (un archivo, una página o un comentario que le pide hacer otra cosa) | ✓ | ✓ | | 2×2 = **4** | La IA no tiene permiso de publicar: los integrantes hacen los commits, los PRs y los cambios en servidores; la IA prepara archivos y la persona los revisa antes de subirlos | 1×2 = **2** |
| IA5 | **Dependencia excesiva**: el equipo no entiende lo que entrega y no puede mantenerlo ni defenderlo | | ✓ | ✓ | 2×2 = **4** | Cada integrante explica sus cambios; la IA explica cada pieza antes de que se acepte; defensas individuales | 1×2 = **2** |
| IA6 | **Falta de trazabilidad** sobre qué hizo la IA | | ✓ | | 2×2 = **4** | Los commits asistidos dicen `IA: asistido (Claude). Revisado por …`; bitácora de uso de IA con herramienta, propósito, verificación y quién revisó cada uso (`docs/bitacora_uso_IA.pdf`) | 1×1 = **1** |

## 5. Resumen

| Riesgo | Inherente alto (6-9) | Residual alto (6-9) | Residual medio (3-4) | Residual bajo (1-2) |
|---|---|---|---|---|
| Confidencialidad (R1-R10) | 8 | 1 (R6) | 7 | 2 |
| Integridad (R11-R17) | 5 | 0 | 4 | 3 |
| Disponibilidad (R18-R25) | 7 | 0 | 3 | 5 |
| IA (IA1-IA6) | 3 | 1 (IA1) | 2 | 3 |

- **El riesgo residual más alto es la fuga de secretos (R6 / IA1).** No depende de un servidor sino de un descuido
  humano, y ya pasó una vez. La defensa que queda es rotar el secreto en cuanto se expone y dejarlo en la bitácora.
- **Riesgos aceptados**, por costo o por alcance del proyecto: una sola instancia de la API en nodo1 (R19), el
  crédito de Azure (R22), el HomeLab en casa (R23), el correo en la URL de la búsqueda de admin (R10), la
  dependencia de la laptop para la CA (R16) y la falta de un canal de alertas (R24).
- **Mejoras propuestas** para después de la entrega: Alertmanager con aviso por correo, búsqueda de admin por
  `POST`, una segunda instancia de la API en nodo2 detrás del mismo dominio, y firmar el ejecutable de Windows
  (hoy Smart App Control lo bloquea en equipos que lo tienen activo).

## 6. Cómo mantenerlo

Revisar esta matriz cada vez que se agregue una ruta, un servicio o un puerto, y después de cualquier incidente.
Las defensas se comprueban con los comandos de la sección "Cómo comprobarlo" de cada carpeta de `infraestructura/`.
