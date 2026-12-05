"""CSV y JSON del ETL con administradores de contexto: escritura atómica, importados y exportes."""

import json
import logging
from datetime import UTC, date, datetime
from decimal import Decimal
from pathlib import Path

import pytest
from memoria import BaseMemoria

from conftest import HOY, uid
from kaizen.etl.archivos import (
    EPOCA,
    EscrituraAtomica,
    LectorArchivos,
    escribir_csv,
    escribir_json,
    leer_csv,
    leer_json,
)
from kaizen.etl.extraccion import DatosOrigen
from kaizen.etl.proceso import ProcesoEtl

LLAVE = "33" * 32
AHORA = datetime(2026, 11, 25, 18, 0, tzinfo=UTC)


def test_escritura_atomica_reemplaza_solo_si_todo_salio_bien(tmp_path: Path) -> None:
    destino = tmp_path / "datos.txt"
    with EscrituraAtomica(destino) as f:
        f.write("versión 1")
    assert destino.read_text(encoding="utf-8") == "versión 1"

    with pytest.raises(RuntimeError), EscrituraAtomica(destino) as f:
        f.write("a medias")
        raise RuntimeError("se cortó")
    assert destino.read_text(encoding="utf-8") == "versión 1", (
        "una falla no toca el archivo anterior"
    )
    assert [p.name for p in tmp_path.iterdir()] == ["datos.txt"], "y no deja temporales"


def test_json_y_csv_de_ida_y_vuelta(tmp_path: Path) -> None:
    datos = {
        "dia": date(2026, 11, 25),
        "en": AHORA,
        "valor": Decimal("1.5"),
        "lista": [1, "dos"],
        "ñ": "sí",
    }
    escribir_json(tmp_path / "a" / "x.json", datos)
    assert leer_json(tmp_path / "a" / "x.json") == {
        "dia": "2026-11-25",
        "en": "2026-11-25T18:00:00+00:00",
        "valor": 1.5,
        "lista": [1, "dos"],
        "ñ": "sí",
    }
    filas = [
        {"a": 1, "b": date(2026, 1, 2), "extra": "se ignora"},
        {"a": None, "b": "texto, con coma"},
    ]
    assert escribir_csv(tmp_path / "x.csv", filas, ["a", "b"]) == 2
    assert leer_csv(tmp_path / "x.csv") == [
        {"a": "1", "b": "2026-01-02"},
        {"a": "", "b": "texto, con coma"},
    ]


def test_lector_de_importados(tmp_path: Path) -> None:
    lector = LectorArchivos(tmp_path / "no-existe")
    assert lector.registros({}).empty and lector.senales().empty and lector.leidos == []
    assert lector.ilegibles == []

    entrada = tmp_path / "entrada"
    escribir_csv(
        entrada / "registros_papel.csv",
        [
            {
                "habito_id": uid(100),
                "fecha": "2026-11-20",
                "cumplido": "sí",
                "valor": "30",
                "registrado_en": "",
            },
            {
                "habito_id": uid(999),
                "fecha": "ayer",
                "cumplido": "x",
                "valor": "",
                "registrado_en": "2026-11-20T08:00:00",
            },
        ],
        ["habito_id", "usuario_id", "fecha", "cumplido", "valor", "registrado_en"],
    )
    escribir_json(
        entrada / "senales_app.json",
        [{"usuario_id": uid(1), "fecha": "2026-11-20", "animo": 4, "energia": "5"}],
    )
    (entrada / "notas.txt").write_text("no se lee", encoding="utf-8")
    lector = LectorArchivos(entrada)
    registros = lector.registros({uid(100): uid(0)})
    senales = lector.senales()
    assert lector.leidos == ["registros_papel.csv", "senales_app.json"]
    primero = registros.iloc[0]
    assert (primero["usuario_id"], primero["fecha"], primero["valor"], primero["origen"]) == (
        uid(0),
        date(2026, 11, 20),
        30.0,
        "importado",
    )
    assert primero["registrado_en"] == EPOCA, (
        "sin fecha de registro: pierde contra la base si hay duplicado"
    )
    assert registros.iloc[1]["fecha"] == "ayer", (
        "la fecha ilegible se queda como texto (la limpieza la rechaza)"
    )
    assert registros.iloc[1]["registrado_en"].tzinfo is not None
    assert (senales.iloc[0]["animo"], senales.iloc[0]["energia"]) == (4, 5)


def test_corrida_con_importados_y_exportes(origen: DatosOrigen, tmp_path: Path) -> None:
    entrada = tmp_path / "entrada"
    escribir_csv(
        entrada / "registros.csv",
        [
            # Lectura del jueves 19 (en la base: no cumplido, 03:00); el importado es más reciente
            {
                "habito_id": uid(200),
                "fecha": "2026-11-19",
                "cumplido": "si",
                "valor": "20",
                "registrado_en": "2026-11-19T23:00:00+00:00",
            },
            {"habito_id": uid(999), "fecha": "2026-11-21", "cumplido": "si"},  # hábito inexistente
            {"habito_id": uid(200), "fecha": "2030-01-01", "cumplido": "si"},  # futuro
            {
                "habito_id": uid(200),
                "fecha": "2026-11-20",
                "cumplido": "quizá",
            },  # cumplido inválido
        ],
        ["habito_id", "fecha", "cumplido", "valor", "registrado_en"],
    )
    escribir_json(
        entrada / "senales.json",
        [
            {"usuario_id": uid(5), "fecha": "2026-11-24", "animo": 4, "energia": 4},
            {
                "usuario_id": uid(77),
                "fecha": "2026-11-24",
                "animo": 4,
                "energia": 4,
            },  # usuario inexistente
            {
                "usuario_id": uid(5),
                "fecha": "2026-11-23",
                "animo": 9,
                "energia": 4,
            },  # fuera de dominio
        ],
    )
    base = BaseMemoria()
    etl = ProcesoEtl(lambda: origen, base, LLAVE, tmp_path, HOY, AHORA).correr()
    assert etl["importados"] == {
        "archivos": ["registros.csv", "senales.json"],
        "ilegibles": [],
        "registros": 4,
        "senales": 3,
    }
    c = etl["cuarentena"]
    assert (c["habito-inexistente"], c["fecha-fuera-de-rango"], c["cumplido-invalido"]) == (1, 1, 1)
    assert c["duplicado"] == 1, "el de la base, más viejo, se va a cuarentena como duplicado"
    assert (c["usuario-inexistente"], c["senal-fuera-de-dominio"]) == (1, 1)
    sabado = base["resumen_diario"].todos()
    assert any(
        h.get("categoria_clave") == "educacion"
        and h["cumplido"]
        and d["fecha"].date() == date(2026, 11, 19)
        for d in sabado
        for h in d["habitos"]
    ), "el registro importado reemplaza al de la base en el resumen"

    exportes = tmp_path / "exportes"
    assert sorted(p.name for p in exportes.iterdir()) == [
        "indicadores.csv",
        "panel.json",
        "regiones.csv",
    ]
    panel = json.loads((exportes / "panel.json").read_text(encoding="utf-8"))
    assert [i["codigo"] for i in panel["indicadores"]] == [f"I{n}" for n in range(1, 9)]
    largas = leer_csv(exportes / "indicadores.csv")
    assert {"codigo", "titulo", "etiqueta", "campo", "valor"} == set(largas[0])
    assert {f["codigo"] for f in largas} >= {"I1", "I2", "I7"}
    assert len(leer_csv(exportes / "regiones.csv")) == 3
    cuarentena = leer_csv(tmp_path / "cuarentena" / f"cuarentena_{HOY.isoformat()}.csv")
    assert len(cuarentena) == 6 and {"motivo", "tabla"} <= set(cuarentena[0])
    assert "usuario_id" not in cuarentena[0] and "habito_id" not in cuarentena[0]
    calidad = leer_json(tmp_path / "calidad" / "ultima_corrida.json")
    assert calidad["importados"]["registros"] == 4


def test_lector_omite_archivos_ilegibles(tmp_path: Path, caplog: pytest.LogCaptureFixture) -> None:
    """try-except-else-finally: los dañados se omiten (except), el bueno entra (else) y todos
    quedan en la bitácora (finally)."""
    entrada = tmp_path / "entrada"
    escribir_json(
        entrada / "senales_a.json",
        [{"usuario_id": uid(1), "fecha": "2026-11-20", "animo": 4, "energia": 5}],
    )
    (entrada / "senales_b.json").write_text("[{no es json", encoding="utf-8")
    (entrada / "senales_c.json").write_text("[1, 2]", encoding="utf-8")
    (entrada / "registros_d.csv").write_bytes(b"habito_id,fecha\n\xff\xfe,2026-11-20\n")
    lector = LectorArchivos(entrada)
    with caplog.at_level(logging.INFO, logger="kaizen.etl"):
        senales = lector.senales()
        registros = lector.registros({})
    assert len(senales) == 1 and registros.empty
    assert lector.leidos == ["senales_a.json"]
    assert lector.ilegibles == ["senales_b.json", "senales_c.json", "registros_d.csv"]
    revisados = [r for r in caplog.records if "revisada en" in r.getMessage()]
    assert len(revisados) == 4
    assert sum("ilegible" in r.getMessage() for r in caplog.records) == 3
