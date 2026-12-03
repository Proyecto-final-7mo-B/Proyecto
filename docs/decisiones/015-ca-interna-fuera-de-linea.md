# Decisión 015: CA interna propia y fuera de línea

- **Estado:** Vigente · 18-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

etcd, Patroni, PostgreSQL, MongoDB y Grafana necesitan TLS con autenticación mutua entre equipos sin nombre público.

## Alternativas consideradas

- Certificados autofirmados por servicio: sin cadena de confianza común no hay mTLS manejable.
- Dejar la CA en nodo1 (así se creó al inicio): un nodo comprometido podría emitir certificados; se sacó el 21-nov-2026.

## Decisión

CA ECDSA P-256 (1 año) cuya llave vive solo cifrada (PKCS#8, scrypt + AES-256) fuera de los servidores, con segunda copia fuera de línea. Cada servicio genera su llave en su servidor; solo viajan CSR y certificado. Certificados de 90 días (`infraestructura/03_pki_certificados/`).

## Consecuencias

- Renovar antes del 16-feb-2027 (etcd) y del 19-feb-2027 (Patroni y HomeLab); CA nueva antes del 18-nov-2027.
- Prometheus alerta 21 días antes de cada vencimiento.
