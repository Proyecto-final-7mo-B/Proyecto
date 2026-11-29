"""La cuenta del usuario (contrato v1.9, §6.2) con el repositorio falso."""

import uuid
from datetime import UTC, date, datetime, timedelta
from uuid import UUID

import pytest
from fastapi.testclient import TestClient

from conftest import CLAVE, Reloj, RepoCuentaFalso, _hasher
from kaizen.infraestructura.seguridad.cifrado import CifradorCapsulas
from kaizen.infraestructura.seguridad.tokens import EmisorTokens

CUENTA = "/api/v1/cuenta"
NUEVA = "Otra-contrasena-larga-2026"


@pytest.fixture
def mia(repo_cuenta: RepoCuentaFalso, usuario_id: UUID) -> dict[str, object]:
    return repo_cuenta.agregar(usuario_id)


def test_ver_la_cuenta_sin_cache(
    cliente: TestClient, cabeceras: dict[str, str], mia: dict[str, object]
) -> None:
    r = cliente.get(CUENTA, headers=cabeceras)
    assert r.status_code == 200
    assert r.headers["Cache-Control"] == "no-store"
    c = r.json()
    assert c["email"] == "daniela@kaizen.test" and c["region"] == "MX-NORTE"
    assert c["consentimiento_senales"] is False and c["consentimiento_senales_en"] is None
    assert "password_hash" not in c and "intentos_fallidos" not in c


def test_cuenta_borrada_es_404(cliente: TestClient, cabeceras: dict[str, str]) -> None:
    assert cliente.get(CUENTA, headers=cabeceras).status_code == 404


def test_cambiar_nombre_solo_el_nombre(
    cliente: TestClient, cabeceras: dict[str, str], mia: dict[str, object]
) -> None:
    r = cliente.patch(CUENTA, json={"nombre": "  Dani  "}, headers=cabeceras)
    assert r.status_code == 200 and r.json()["nombre"] == "Dani"
    for cuerpo in (
        {"email": "otro@kaizen.test"},
        {"nombre": "Dani", "pais": "AR"},
        {"nombre": " "},
    ):
        assert cliente.patch(CUENTA, json=cuerpo, headers=cabeceras).status_code == 422


def test_cambiar_contrasena_cierra_las_demas_sesiones(
    cliente: TestClient,
    emisor: EmisorTokens,
    repo_cuenta: RepoCuentaFalso,
    usuario_id: UUID,
    mia: dict[str, object],
) -> None:
    par = emisor.emitir_par(usuario_id, "MX-NORTE", "usuario")
    otra = {"jti": uuid.uuid4(), "familia": uuid.uuid4(), "revocada": False}
    esta = {"jti": par.jti_sesion, "familia": par.familia, "revocada": False}
    repo_cuenta.sesiones[usuario_id] = [esta, otra]
    cabeceras = {"Authorization": f"Bearer {par.acceso}"}
    antes = mia["password_hash"]
    r = cliente.put(
        f"{CUENTA}/contrasena", json={"actual": CLAVE, "nueva": NUEVA}, headers=cabeceras
    )
    assert r.status_code == 204 and r.headers["Cache-Control"] == "no-store"
    assert otra["revocada"] is True and esta["revocada"] is False
    assert mia["password_hash"] != antes  # se guardó un hash nuevo
    r = cliente.put(
        f"{CUENTA}/contrasena", json={"actual": CLAVE, "nueva": NUEVA}, headers=cabeceras
    )
    assert r.status_code == 401  # la vieja ya no sirve


def test_contrasena_actual_mala_cuenta_para_el_bloqueo(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_cuenta: RepoCuentaFalso,
    mia: dict[str, object],
    reloj: Reloj,
) -> None:
    mia["intentos_fallidos"] = 8
    cuerpo = {"actual": "no-es-esta-contrasena", "nueva": NUEVA}
    r = cliente.put(f"{CUENTA}/contrasena", json=cuerpo, headers=cabeceras)
    assert r.status_code == 401 and r.json()["type"].endswith("/credenciales-invalidas")
    assert mia["intentos_fallidos"] == 9
    assert cliente.put(f"{CUENTA}/contrasena", json=cuerpo, headers=cabeceras).status_code == 401
    assert mia["bloqueado_hasta"] == reloj.ahora + timedelta(minutes=15)  # el décimo bloquea
    r = cliente.put(
        f"{CUENTA}/contrasena", json={"actual": CLAVE, "nueva": NUEVA}, headers=cabeceras
    )
    assert r.status_code == 429 and "Retry-After" in r.headers  # bloqueada aunque sea la buena
    assert repo_cuenta.bitacora == [("usuario.cambio_contrasena", "fallo")] * 2


@pytest.mark.parametrize("nueva", ["corta", "daniela@kaizen.test"])
def test_nueva_contrasena_invalida_es_422(
    cliente: TestClient, cabeceras: dict[str, str], mia: dict[str, object], nueva: str
) -> None:
    r = cliente.put(
        f"{CUENTA}/contrasena", json={"actual": CLAVE, "nueva": nueva}, headers=cabeceras
    )
    assert r.status_code == 422
    assert r.json()["errores"][0]["campo"] == "nueva"


def test_nueva_igual_a_la_actual_es_422(
    cliente: TestClient, cabeceras: dict[str, str], mia: dict[str, object]
) -> None:
    mia["password_hash"] = _hasher.hashear(NUEVA)
    r = cliente.put(
        f"{CUENTA}/contrasena", json={"actual": NUEVA, "nueva": NUEVA}, headers=cabeceras
    )
    assert r.status_code == 422 and r.json()["errores"][0]["campo"] == "nueva"


def test_consentimientos(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_cuenta: RepoCuentaFalso,
    usuario_id: UUID,
    mia: dict[str, object],
) -> None:
    url = f"{CUENTA}/consentimientos"
    r = cliente.put(url, json={"senales": True}, headers=cabeceras)
    assert r.status_code == 200 and r.json() == {"senales": True, "senales_borradas": 0}
    assert cliente.get(CUENTA, headers=cabeceras).json()["consentimiento_senales"] is True
    repo_cuenta.senales[usuario_id] = 42
    r = cliente.put(url, json={"senales": False}, headers=cabeceras)
    assert r.json() == {"senales": False, "senales_borradas": 42}
    assert cliente.get(CUENTA, headers=cabeceras).json()["consentimiento_senales"] is False
    for malo in ("no", 0, None):
        assert cliente.put(url, json={"senales": malo}, headers=cabeceras).status_code == 422


def test_descargar_mis_datos(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_cuenta: RepoCuentaFalso,
    usuario_id: UUID,
    mia: dict[str, object],
) -> None:
    abierta, sellada = uuid.uuid4(), uuid.uuid4()
    cifrado = CifradorCapsulas(bytes(range(32))).cifrar("Para mi yo de 7 días", abierta)
    repo_cuenta.exportes[usuario_id] = {
        "habitos": [{"id": uuid.uuid4(), "nombre": "Leer", "meta": 15.0}],
        "senales": [{"fecha": date(2026, 11, 20), "animo": 4, "energia": 3}],
        "capsulas": [
            {"id": abierta, "estado": "abierta", "mensaje_cifrado": cifrado},
            {"id": sellada, "estado": "sellada"},
        ],
    }
    r = cliente.get(f"{CUENTA}/datos", headers=cabeceras)
    assert r.status_code == 200
    assert r.headers["Content-Disposition"] == 'attachment; filename="kaizen-mis-datos.json"'
    assert r.headers["Cache-Control"] == "no-store"
    datos = r.json()
    assert datos["cuenta"]["email"] == "daniela@kaizen.test"
    assert datos["cuenta"]["fecha_registro"] == "2026-11-01T12:00:00Z"  # instantes con Z
    assert datos["senales"] == [{"fecha": "2026-11-20", "animo": 4, "energia": 3}]
    con, sin = datos["capsulas"]
    assert con["mensaje"] == "Para mi yo de 7 días" and "mensaje_cifrado" not in con
    assert sin["mensaje"] is None  # sellada: el mensaje no sale
    assert datos["exportado_en"].endswith("Z")


def test_eliminar_cuenta_pide_la_contrasena(
    cliente: TestClient,
    cabeceras: dict[str, str],
    repo_cuenta: RepoCuentaFalso,
    usuario_id: UUID,
    mia: dict[str, object],
) -> None:
    r = cliente.request("DELETE", CUENTA, json={"contrasena": "no-es-esta"}, headers=cabeceras)
    assert r.status_code == 401 and usuario_id in repo_cuenta.cuentas
    assert cliente.request("DELETE", CUENTA, headers=cabeceras).status_code == 422
    r = cliente.request("DELETE", CUENTA, json={"contrasena": CLAVE}, headers=cabeceras)
    assert r.status_code == 204 and usuario_id not in repo_cuenta.cuentas


def test_sin_token_es_401(cliente: TestClient) -> None:
    assert cliente.get(CUENTA).status_code == 401
    assert cliente.get(f"{CUENTA}/datos").status_code == 401
    assert cliente.request("DELETE", CUENTA, json={"contrasena": CLAVE}).status_code == 401


def test_reloj_de_la_exportacion(
    cliente: TestClient, cabeceras: dict[str, str], mia: dict[str, object], reloj: Reloj
) -> None:
    reloj.ahora = datetime(2026, 11, 29, 3, 0, 0, tzinfo=UTC)
    assert cliente.get(f"{CUENTA}/datos", headers=cabeceras).json()["exportado_en"] == (
        "2026-11-29T03:00:00Z"
    )
