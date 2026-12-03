"""Cómo se arma el objeto logro con el hábito con el que se obtuvo."""

import uuid

from kaizen.infraestructura.postgres.repositorio_logros import logro


def fila(habito_id: uuid.UUID | None, nombre: str | None) -> dict[str, object]:
    return {"clave": "racha_7", "habito_id": habito_id, "habito_nombre": nombre}


def test_con_habito() -> None:
    hid = uuid.uuid4()
    assert logro(fila(hid, "Leer"))["habito"] == {"id": hid, "nombre": "Leer"}


def test_sin_habito() -> None:
    assert logro(fila(None, None))["habito"] is None


def test_habito_eliminado_no_rompe_la_respuesta() -> None:
    """Hallazgo de OWASP ZAP (1-dic): al eliminar un hábito, el logro se queda con su id pero el
    hábito ya no existe; antes la respuesta llevaba nombre null y /logros daba 500."""
    assert logro(fila(uuid.uuid4(), None))["habito"] is None
