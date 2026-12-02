"""FuenteClusterPatroni contra un "Patroni" de prueba con mTLS de verdad (CA, servidor y cliente
generados aquí, en memoria del test): sin certificado de cliente no hay respuesta, y si un nodo
no responde se pregunta al siguiente."""

import datetime as dt
import ipaddress
import json
import ssl
import threading
from collections.abc import Iterator
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any

import pytest
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

from kaizen.infraestructura.patroni import ClusterApagado, FuenteClusterPatroni, separar_urls

ESTADO = {"scope": "kaizen", "members": [{"name": "nodo2", "role": "leader", "state": "running"}]}


def _nombre(cn: str) -> x509.Name:
    return x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, cn)])


def _certificado(
    cn: str,
    llave: ec.EllipticCurvePrivateKey,
    emisor: x509.Name,
    llave_emisor: ec.EllipticCurvePrivateKey,
    *,
    ca: bool = False,
    uso: x509.ObjectIdentifier | None = None,
    ip: str | None = None,
) -> x509.Certificate:
    ahora = dt.datetime.now(dt.UTC)
    b = (
        x509.CertificateBuilder()
        .subject_name(_nombre(cn))
        .issuer_name(emisor)
        .public_key(llave.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(ahora - dt.timedelta(minutes=1))
        .not_valid_after(ahora + dt.timedelta(days=1))
        .add_extension(x509.BasicConstraints(ca=ca, path_length=None), critical=True)
    )
    if ca:
        b = b.add_extension(
            x509.KeyUsage(
                digital_signature=True,
                content_commitment=False,
                key_encipherment=False,
                data_encipherment=False,
                key_agreement=False,
                key_cert_sign=True,
                crl_sign=True,
                encipher_only=False,
                decipher_only=False,
            ),
            critical=True,
        ).add_extension(
            x509.SubjectKeyIdentifier.from_public_key(llave.public_key()), critical=False
        )
    else:
        b = b.add_extension(
            x509.AuthorityKeyIdentifier.from_issuer_public_key(llave_emisor.public_key()),
            critical=False,
        )
    if uso is not None:
        b = b.add_extension(x509.ExtendedKeyUsage([uso]), critical=False)
    if ip is not None:
        b = b.add_extension(
            x509.SubjectAlternativeName([x509.IPAddress(ipaddress.ip_address(ip))]),
            critical=False,
        )
    return b.sign(llave_emisor, hashes.SHA256())


def _guardar(carpeta: Path, nombre: str, cert: x509.Certificate, llave: Any) -> tuple[str, str]:
    crt, key = carpeta / f"{nombre}.crt", carpeta / f"{nombre}.key"
    crt.write_bytes(cert.public_bytes(serialization.Encoding.PEM))
    key.write_bytes(
        llave.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        )
    )
    return str(crt), str(key)


@pytest.fixture(scope="module")
def pki(tmp_path_factory: pytest.TempPathFactory) -> dict[str, str]:
    """Una CA interna, el certificado del servidor (con su IP en el SAN) y el del cliente."""
    carpeta = tmp_path_factory.mktemp("pki")
    llave_ca = ec.generate_private_key(ec.SECP256R1())
    ca = _certificado("Kaizen Test CA", llave_ca, _nombre("Kaizen Test CA"), llave_ca, ca=True)
    llave_srv = ec.generate_private_key(ec.SECP256R1())
    srv = _certificado(
        "nodo-prueba",
        llave_srv,
        ca.subject,
        llave_ca,
        uso=ExtendedKeyUsageOID.SERVER_AUTH,
        ip="127.0.0.1",
    )
    llave_cli = ec.generate_private_key(ec.SECP256R1())
    cli = _certificado(
        "kaizen-api-patroni",
        llave_cli,
        ca.subject,
        llave_ca,
        uso=ExtendedKeyUsageOID.CLIENT_AUTH,
    )
    ca_crt, _ = _guardar(carpeta, "ca", ca, llave_ca)
    srv_crt, srv_key = _guardar(carpeta, "servidor", srv, llave_srv)
    cli_crt, cli_key = _guardar(carpeta, "cliente", cli, llave_cli)
    return {
        "ca": ca_crt,
        "srv_crt": srv_crt,
        "srv_key": srv_key,
        "cli_crt": cli_crt,
        "cli_key": cli_key,
    }


class _Patroni(BaseHTTPRequestHandler):
    rutas: list[str] = []

    def do_GET(self) -> None:
        _Patroni.rutas.append(self.path)
        cuerpo = json.dumps(ESTADO).encode()
        self.send_response(200 if self.path == "/cluster" else 404)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(cuerpo)))
        self.end_headers()
        self.wfile.write(cuerpo)

    def log_message(self, *args: Any) -> None:  # sin ruido en la salida de pytest
        pass


@pytest.fixture
def servidor(pki: dict[str, str]) -> Iterator[str]:
    """Un "Patroni" en 127.0.0.1 que exige certificado de cliente firmado por la CA."""
    ctx = ssl.create_default_context(ssl.Purpose.CLIENT_AUTH, cafile=pki["ca"])
    ctx.verify_mode = ssl.CERT_REQUIRED
    ctx.load_cert_chain(pki["srv_crt"], pki["srv_key"])
    httpd = HTTPServer(("127.0.0.1", 0), _Patroni)
    httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
    hilo = threading.Thread(target=httpd.serve_forever, daemon=True)
    hilo.start()
    _Patroni.rutas = []
    try:
        yield f"https://127.0.0.1:{httpd.server_address[1]}"
    finally:
        httpd.shutdown()
        httpd.server_close()


def _fuente(pki: dict[str, str], *urls: str) -> FuenteClusterPatroni:
    return FuenteClusterPatroni(list(urls), pki["ca"], pki["cli_crt"], pki["cli_key"], espera=1)


def test_lee_el_cluster_con_mtls(pki: dict[str, str], servidor: str) -> None:
    assert _fuente(pki, servidor).estado() == ESTADO
    assert _Patroni.rutas == ["/cluster"]  # solo GET /cluster


def test_si_un_nodo_no_responde_pregunta_al_siguiente(
    pki: dict[str, str], servidor: str, tmp_path: Path
) -> None:
    caido = "https://127.0.0.1:1"  # nadie escucha ahí
    assert _fuente(pki, caido, servidor).estado() == ESTADO


def test_ningun_nodo_responde_es_none(pki: dict[str, str]) -> None:
    assert _fuente(pki, "https://127.0.0.1:1", "https://127.0.0.1:2").estado() is None


def test_sin_certificado_de_cliente_patroni_no_responde(pki: dict[str, str], servidor: str) -> None:
    """Con un certificado que la CA no firmó, el saludo TLS falla: None, no una excepción."""
    llave = ec.generate_private_key(ec.SECP256R1())
    ajeno = _certificado("intruso", llave, _nombre("intruso"), llave)
    carpeta = Path(pki["ca"]).parent
    crt, key = _guardar(carpeta, "ajeno", ajeno, llave)
    assert FuenteClusterPatroni([servidor], pki["ca"], crt, key, espera=1).estado() is None


def test_verifica_al_servidor(pki: dict[str, str], servidor: str) -> None:
    """Si el servidor no es de nuestra CA (aquí: verificamos con la del cliente ajeno), None."""
    llave = ec.generate_private_key(ec.SECP256R1())
    otra_ca = _certificado("Otra CA", llave, _nombre("Otra CA"), llave, ca=True)
    carpeta = Path(pki["ca"]).parent
    otra, _ = _guardar(carpeta, "otra_ca", otra_ca, llave)
    fuente = FuenteClusterPatroni([servidor], otra, pki["cli_crt"], pki["cli_key"], espera=1)
    assert fuente.estado() is None


def test_sin_archivos_de_certificado_es_none(tmp_path: Path) -> None:
    falta = str(tmp_path / "no-existe.pem")
    assert FuenteClusterPatroni(["https://127.0.0.1:1"], falta, falta, falta).estado() is None


def test_urls_que_no_son_https_se_ignoran(pki: dict[str, str]) -> None:
    assert _fuente(pki, "http://127.0.0.1:8008", "nada").estado() is None


def test_cluster_apagado_y_separar_urls() -> None:
    assert ClusterApagado().estado() is None
    assert separar_urls("") == []
    assert separar_urls(" https://a:8008 , ,https://b:8008") == [
        "https://a:8008",
        "https://b:8008",
    ]
