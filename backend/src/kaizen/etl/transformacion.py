"""Etapas 3 y 4 · Seudonimizar y transformar: arma los documentos de `resumen_diario`,
`metricas_globales` y `referencias`.

Ningún documento lleva nombre, correo, id de usuario o de hábito, nombre del hábito ni nada de la
cápsula: cada usuario es su `usuario_sdn` (HMAC con la llave de la analítica). Los agregados entre
usuarios solo se publican con 5 o más.
"""

from collections.abc import Callable, Iterable
from datetime import UTC, date, datetime
from typing import Any

import pandas as pd

from kaizen.etl.extraccion import DatosOrigen

K_MINIMO = 5


def instante(dia: date) -> datetime:
    """Un día se guarda como ISODate a las 00:00 UTC (MongoDB no tiene "fecha sin hora")."""
    return datetime(dia.year, dia.month, dia.day, tzinfo=UTC)


def _nulo(valor: Any) -> Any:
    return None if valor is None or (isinstance(valor, float) and pd.isna(valor)) else valor


def enriquecer(dias: pd.DataFrame, origen: DatosOrigen) -> pd.DataFrame:
    """Agrega categoría, subcategoría, zona, prioridad y volumen en la unidad base."""
    cat = origen.categorias.set_index("categoria_id")
    sub = origen.subcategorias.set_index("subcategoria_id")
    habitos = origen.habitos.set_index("habito_id")
    factores = {
        (str(u.subcategoria_id), str(u.unidad)): u.factor_a_base
        for u in origen.unidades.itertuples(index=False)
    }
    factor_habito = {
        h.habito_id: factores.get((str(h.subcategoria_id), str(h.unidad)))
        for h in origen.habitos.itertuples(index=False)
    }
    zonas = dict(zip(origen.evidencia["habito_id"], origen.evidencia["zona"], strict=True))
    df = dias.copy()
    df["categoria"] = df["categoria_id"].map(cat["categoria"])
    df["categoria_clave"] = df["categoria_id"].map(cat["categoria_clave"])
    df["subcategoria"] = df["subcategoria_id"].map(sub["subcategoria"])
    df["subcategoria_clave"] = df["subcategoria_id"].map(sub["subcategoria_clave"])
    df["sentido"] = df["subcategoria_id"].map(sub["sentido"])
    df["zona_evidencia"] = df["habito_id"].map(zonas).fillna("sin_referencia")
    df["prioridad"] = df["habito_id"].map(habitos["prioridad"]).astype("Int64")
    factor = df["habito_id"].map(factor_habito).astype(float)
    df["volumen_base"] = (df["valor"].astype(float) * factor).where(df["cumplido"])
    return df


def por_usuario_dia(dias: pd.DataFrame, usuarios: pd.DataFrame) -> pd.DataFrame:
    """Un renglón por usuario y día: programados, cumplidos, porcentaje y si registró algo (usuario
    activo).
    """
    tabla = (
        dias.assign(cumplido_prog=dias["programado"] & dias["cumplido"])
        .groupby(["usuario_id", "fecha"], sort=True)
        .agg(
            programados=("programado", "sum"),
            cumplidos=("cumplido_prog", "sum"),
            activo=("registro", "any"),
        )
        .reset_index()
    )
    tabla["porcentaje"] = (tabla["cumplidos"] / tabla["programados"] * 100).round(2)
    tabla.loc[tabla["programados"] == 0, "porcentaje"] = None
    regiones = dict(zip(usuarios["usuario_id"], usuarios["region"], strict=True))
    tabla["region"] = tabla["usuario_id"].map(regiones)
    return tabla


def documentos_resumen(
    dias: pd.DataFrame,
    usuario_dia: pd.DataFrame,
    senales: pd.DataFrame,
    logros: pd.DataFrame,
    sdn: Callable[[str], str],
    desde: date,
    ahora: datetime,
) -> Iterable[dict[str, Any]]:
    """`resumen_diario`: un documento por usuario y día desde `desde`."""
    senal = {
        (s.usuario_id, s.fecha): {"animo": int(s.animo), "energia": int(s.energia)}
        for s in senales.itertuples(index=False)
    }
    logros_dia: dict[tuple[str, date], list[str]] = {}
    for lg in logros.itertuples(index=False):
        logros_dia.setdefault((lg.usuario_id, lg.obtenido), []).append(lg.logro_clave)
    habitos_dia: dict[tuple[str, date], list[dict[str, Any]]] = {}
    for d in dias[dias["fecha"] >= desde].itertuples(index=False):
        capsula = (
            None
            if pd.isna(d.capsula_objetivo)
            else {
                "activa": not bool(d.capsula_abierta),
                "racha_objetivo": int(d.capsula_objetivo),
                "abierta": bool(d.capsula_abierta),
            }
        )
        habitos_dia.setdefault((d.usuario_id, d.fecha), []).append(
            {
                "categoria": d.categoria,
                "categoria_clave": d.categoria_clave,
                "subcategoria_clave": d.subcategoria_clave,
                "zona_evidencia": d.zona_evidencia,
                "prioridad": None if pd.isna(d.prioridad) else int(d.prioridad),
                "programado": bool(d.programado),
                "cumplido": bool(d.cumplido),
                "protegido": bool(d.protegido),
                "nivel": int(d.nivel),
                "racha": int(d.racha),
                "hora": None if pd.isna(d.hora) else int(d.hora),
                "volumen_base": None
                if pd.isna(d.volumen_base)
                else round(float(d.volumen_base), 3),
                "dias_desde_creacion": int(d.dias_desde_creacion),
                "capsula": capsula,
            }
        )
    for u in usuario_dia[usuario_dia["fecha"] >= desde].itertuples(index=False):
        llave = (u.usuario_id, u.fecha)
        yield {
            "usuario_sdn": sdn(u.usuario_id),
            "region": u.region,
            "fecha": instante(u.fecha),
            "programados": int(u.programados),
            "cumplidos": int(u.cumplidos),
            "porcentaje": _nulo(u.porcentaje),
            "habitos": habitos_dia.get(llave, []),
            "senal": senal.get(llave),
            "logros_nuevos": logros_dia.get(llave, []),
            "actualizado_en": ahora,
        }


def documentos_metricas(
    dias: pd.DataFrame,
    usuario_dia: pd.DataFrame,
    capsulas: pd.DataFrame,
    usuarios: pd.DataFrame,
    desde: date,
    ahora: datetime,
) -> list[dict[str, Any]]:
    """`metricas_globales`: por región y día. Las categorías con menos de 5 usuarios se omiten."""
    activos = usuario_dia[usuario_dia["activo"] & (usuario_dia["fecha"] >= desde)]
    base = activos.groupby(["fecha", "region"]).agg(
        usuarios_activos=("usuario_id", "nunique"), cumplimiento=("porcentaje", "mean")
    )
    prog = dias[dias["programado"] & (dias["fecha"] >= desde)]
    por_cat = (
        prog.groupby(["fecha", "region", "categoria"])
        .agg(
            usuarios=("usuario_id", "nunique"),
            habitos=("habito_id", "count"),
            cumplidos=("cumplido", "sum"),
        )
        .reset_index()
    )
    por_cat = por_cat[por_cat["usuarios"] >= K_MINIMO]
    categorias: dict[tuple[date, str], dict[str, Any]] = {}
    for c in por_cat.itertuples(index=False):
        categorias.setdefault((c.fecha, c.region), {})[c.categoria] = {
            "usuarios": int(c.usuarios),
            "habitos": int(c.habitos),
            "cumplimiento": round(float(c.cumplidos) / float(c.habitos) * 100, 2),
        }
    regiones = dict(zip(usuarios["usuario_id"], usuarios["region"], strict=True))
    caps = capsulas.assign(region=capsulas["usuario_id"].map(regiones))
    creadas = caps.groupby(["creada", "region"]).size().to_dict()
    abiertas = caps.dropna(subset=["abierta"]).groupby(["abierta", "region"]).size().to_dict()
    documentos = []
    for (fecha, region), fila in base.iterrows():
        documentos.append(
            {
                "fecha": instante(fecha),
                "region": region,
                "usuarios_activos": int(fila["usuarios_activos"]),
                "cumplimiento": None
                if pd.isna(fila["cumplimiento"])
                else round(float(fila["cumplimiento"]), 2),
                "por_categoria": categorias.get((fecha, region), {}),
                "capsulas": {
                    "creadas": int(creadas.get((fecha, region), 0)),
                    "abiertas": int(abiertas.get((fecha, region), 0)),
                },
                "actualizado_en": ahora,
            }
        )
    return documentos


def documentos_referencias(referencias: pd.DataFrame) -> list[dict[str, Any]]:
    """`referencias`: copia de `referencia_cientifica` con `_id` = clave de la subcategoría."""
    return [
        {
            "_id": r.subcategoria_clave,
            "categoria_clave": r.categoria_clave,
            "subcategoria": r.subcategoria,
            "sentido": r.sentido,
            "periodo": r.periodo,
            "unidad_base": r.unidad_base,
            "optimo_desde": _nulo(r.optimo_desde),
            "optimo_hasta": _nulo(r.optimo_hasta),
            "maximo": _nulo(r.maximo),
            "piso_bajada": _nulo(r.piso_bajada),
            "cita": r.cita,
            "fuentes": r.fuentes,
            "url": r.url,
            "confianza": r.confianza,
            "nota": _nulo(r.nota),
        }
        for r in referencias.itertuples(index=False)
    ]
