"""Piezas compartidas por las pruebas: un repositorio falso en memoria y la app armada con él."""

import base64
import uuid
from collections.abc import Callable
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta
from typing import Any
from uuid import UUID

import pytest
from fastapi.testclient import TestClient

from kaizen.api.main import Servicios, construir_app
from kaizen.aplicacion.puertos import (
    CapsulaAbierta,
    ConsultaEvaluacion,
    Credenciales,
    CuentaLogin,
    DeshacerRegistro,
    FiltroUsuarios,
    HabitoDesdeRecomendacion,
    NuevaCapsula,
    NuevaCuenta,
    NuevoHabito,
    NuevoRegistro,
    Objeto,
    Recomendacion,
    ResultadoRegistro,
    SesionGuardada,
    UsuarioActual,
)
from kaizen.aplicacion.servicios.admin import ServicioAdmin
from kaizen.aplicacion.servicios.analitica import ServicioAnalitica
from kaizen.aplicacion.servicios.autenticacion import ServicioAutenticacion
from kaizen.aplicacion.servicios.capsulas import ServicioCapsulas
from kaizen.aplicacion.servicios.cuenta import ServicioCuenta
from kaizen.aplicacion.servicios.escalera import ServicioEscalera
from kaizen.aplicacion.servicios.habitos import ServicioHabitos
from kaizen.aplicacion.servicios.logros import ServicioLogros
from kaizen.aplicacion.servicios.progreso import ServicioProgreso
from kaizen.aplicacion.servicios.registros import ServicioRegistros
from kaizen.aplicacion.servicios.senales import ServicioSenales
from kaizen.dominio.excepciones import (
    AnaliticaNoDisponible,
    CapsulaSellada,
    ConsentimientoRequerido,
    EnlaceInvalido,
    FechaFueraDeRango,
    HabitoArchivado,
    HabitoRecomendado,
    KaizenError,
    NoEncontrado,
    NombreDuplicado,
    RecomendacionNoDisponible,
    RegionInvalida,
    RegistroRechazado,
    RolInsuficiente,
    SugerenciaResuelta,
    ValidacionError,
)
from kaizen.dominio.reglas.laboratorio import HabitoLaboratorio
from kaizen.dominio.reglas.progreso import DatosProgreso
from kaizen.infraestructura.seguridad.cifrado import CifradorCapsulas
from kaizen.infraestructura.seguridad.contrasenas import HasherContrasenas
from kaizen.infraestructura.seguridad.seudonimos import GeneradorHmac
from kaizen.infraestructura.seguridad.tokens import EmisorTokens, ParTokens

CLAVE = "KaizenDemo2026!"
SEMILLA = base64.b64encode(bytes(range(32))).decode()
HMAC_HEX = "11" * 32
_hasher = HasherContrasenas()
_hash_demo = _hasher.hashear(CLAVE)  # se calcula una vez: Argon2 es lento a propósito


class RepoFalso:
    """Implementa RepositorioAuth en memoria (mismo contrato que el de PostgreSQL)."""

    def __init__(self) -> None:
        self.cuentas: dict[str, CuentaLogin] = {}
        self.sesiones: list[ParTokens] = []
        self.filas_sesion: dict[UUID, dict[str, Any]] = {}  # jti -> fila de la tabla sesion
        self.perder_carrera = False  # simula que otra petición rotó la sesión al mismo tiempo
        self.bitacora: list[tuple[UUID | None, str, str]] = []
        self.correos: dict[UUID, str] = {}  # usuario -> correo en claro (solo para las pruebas)
        self.enlaces: dict[str, dict[str, Any]] = {}  # hash del token -> fila de recuperación

    def agregar(self, correo: str, **cambios: object) -> CuentaLogin:
        cuenta = CuentaLogin(
            id=uuid.uuid4(),
            region="MX-NORTE",
            nombre="Demo",
            rol="usuario",
            password_hash=_hash_demo,
            intentos_fallidos=0,
            bloqueado_hasta=None,
            suspendida=False,
        )
        cuenta = replace(cuenta, **cambios)  # type: ignore[arg-type]
        self.cuentas[GeneradorHmac(HMAC_HEX).correo(correo)] = cuenta
        return cuenta

    def _guardar(self, cuenta: CuentaLogin) -> None:
        for k, v in self.cuentas.items():
            if v.id == cuenta.id:
                self.cuentas[k] = cuenta

    def buscar_cuenta(self, email_hmac: str) -> CuentaLogin | None:
        return self.cuentas.get(email_hmac)

    def registrar_fallo(
        self, cuenta: CuentaLogin, intentos: int, bloqueado_hasta: datetime | None, ip: str | None
    ) -> None:
        self._guardar(replace(cuenta, intentos_fallidos=intentos, bloqueado_hasta=bloqueado_hasta))
        self.bitacora.append((cuenta.id, "auth.login", "fallo"))

    def registrar_exito(
        self, cuenta: CuentaLogin, par: ParTokens, nuevo_hash: str | None, ip: str | None
    ) -> None:
        self._guardar(
            replace(
                cuenta,
                intentos_fallidos=0,
                bloqueado_hasta=None,
                password_hash=nuevo_hash or cuenta.password_hash,
            )
        )
        self.sesiones.append(par)
        self.filas_sesion[par.jti_sesion] = {
            "usuario": cuenta.id,
            "familia": par.familia,
            "revocada": False,
            "reemplazada": False,
        }
        self.bitacora.append((cuenta.id, "auth.login", "exito"))

    def _cuenta(self, usuario_id: UUID) -> CuentaLogin:
        return next(c for c in self.cuentas.values() if c.id == usuario_id)

    def buscar_sesion(self, region: str, usuario_id: UUID, jti: UUID) -> SesionGuardada | None:
        fila = self.filas_sesion.get(jti)
        if fila is None or fila["usuario"] != usuario_id:  # la RLS solo deja ver las propias
            return None
        c = self._cuenta(usuario_id)
        return SesionGuardada(fila["revocada"], fila["reemplazada"], c.nombre, c.rol, c.suspendida)

    def rotar_sesion(
        self, region: str, usuario_id: UUID, jti_viejo: UUID, par: ParTokens, ip: str | None
    ) -> bool:
        vieja = self.filas_sesion[jti_viejo]
        if vieja["revocada"] or self.perder_carrera:
            return False
        vieja.update(revocada=True, reemplazada=True)
        self.filas_sesion[par.jti_sesion] = {
            "usuario": usuario_id,
            "familia": par.familia,
            "revocada": False,
            "reemplazada": False,
        }
        self.bitacora.append((usuario_id, "auth.renovar", "exito"))
        return True

    def revocar_familia(
        self, region: str, usuario_id: UUID, familia: UUID, accion: str, ip: str | None
    ) -> None:
        for fila in self.filas_sesion.values():
            if fila["familia"] == familia:
                fila["revocada"] = True
        self.bitacora.append(
            (usuario_id, accion, "exito" if accion == "auth.salir" else "denegado")
        )

    def auditar(
        self,
        usuario_id: UUID | None,
        region: str | None,
        accion: str,
        resultado: str,
        ip: str | None,
    ) -> None:
        self.bitacora.append((usuario_id, accion, resultado))

    # ---- registro y recuperación (mismas reglas que los procedimientos de la base)

    @staticmethod
    def _region(pais: str, estado: str | None) -> str:
        if pais == "MX":
            regiones = {"JAL": "MX-NORTE", "NLE": "MX-NORTE", "CMX": "MX-CENTRO-SUR"}
            if estado in regiones:
                return regiones[estado]
        elif pais in {"AR", "CO", "PE", "CL"}:
            return "LATAM"
        raise RegionInvalida("País o estado fuera del servicio")  # KZ002

    def registrar_cuenta(
        self, cuenta: NuevaCuenta, emitir: Callable[[str], ParTokens], ip: str | None
    ) -> tuple[str, ParTokens]:
        region = self._region(cuenta.pais, cuenta.estado)
        if cuenta.email_hmac in self.cuentas:
            raise RegistroRechazado("No fue posible completar el registro")  # KZ001
        self.cuentas[cuenta.email_hmac] = CuentaLogin(
            cuenta.id, region, cuenta.nombre, "usuario", cuenta.password_hash, 0, None, False
        )
        self.correos[cuenta.id] = cuenta.email
        par = emitir(region)
        self.filas_sesion[par.jti_sesion] = {
            "usuario": cuenta.id,
            "familia": par.familia,
            "revocada": False,
            "reemplazada": False,
        }
        self.bitacora.append((cuenta.id, "usuario.registro", "exito"))
        return region, par

    def solicitar_recuperacion(
        self, email_hmac: str, token_hash: str, ip: str | None
    ) -> str | None:
        cuenta = self.cuentas.get(email_hmac)
        if cuenta is None or cuenta.suspendida:
            self.bitacora.append((None, "auth.recuperar", "fallo"))
            return None
        suyos = [e for e in self.enlaces.values() if e["usuario"] == cuenta.id]
        if len(suyos) >= 3:  # máximo 3 por hora
            self.bitacora.append((cuenta.id, "auth.recuperar", "denegado"))
            return None
        for e in suyos:  # solo vale el más reciente
            e["usado"] = True
        self.enlaces[token_hash] = {"usuario": cuenta.id, "usado": False, "vencido": False}
        self.bitacora.append((cuenta.id, "auth.recuperar", "exito"))
        return cuenta.nombre

    def restablecer(self, token_hash: str, password_hash: str, ip: str | None) -> None:
        e = self.enlaces.get(token_hash)
        if e is None or e["usado"] or e["vencido"] or self._cuenta(e["usuario"]).suspendida:
            raise EnlaceInvalido("El enlace no es válido o ya venció")  # KZ015
        c = self._cuenta(e["usuario"])
        self._guardar(
            replace(c, password_hash=password_hash, intentos_fallidos=0, bloqueado_hasta=None)
        )
        e["usado"] = True
        for fila in self.filas_sesion.values():  # cierra todas las sesiones
            if fila["usuario"] == c.id:
                fila["revocada"] = True
        self.bitacora.append((c.id, "auth.restablecer", "exito"))


class EnviadorFalso:
    """Implementa EnviadorCorreo: guarda los correos en vez de mandarlos (como Mailpit)."""

    def __init__(self) -> None:
        self.enviados: list[tuple[str, str, str]] = []  # (para, asunto, texto)
        self.falla = False

    def enviar(self, para: str, asunto: str, texto: str) -> None:
        if self.falla:
            raise ConnectionRefusedError("SMTP apagado")
        self.enviados.append((para, asunto, texto))


CATEGORIA = {
    "id": uuid.uuid4(),
    "clave": "ejercicio",
    "nombre": "Ejercicio",
    "color": "#D9480F",
    "icono": "fitness_center",
}
SUBCATEGORIA = {
    "id": uuid.uuid4(),
    "clave": "aerobico_moderado",
    "nombre": "Aeróbico moderado",
    "icono": "directions_bike",
    "sentido": "aumentar",
}
EVALUACION_OPTIMA = {"zona": "optimo", "sentido": "aumentar", "paso": 5.0}
RECOMENDACION = {
    "id": uuid.uuid4(),
    "clave": "caminar_rapido",
    "nombre": "Caminar a paso rápido",
    "categoria": CATEGORIA,
    "subcategoria": SUBCATEGORIA,
    "unidad": "min",
    "meta": 30.0,
    "frecuencia": {"tipo": "dias_semana", "dias_semana": 31, "veces_semana": None},
    "momento": "Después de comer",
    "porque": "La OMS recomienda de 150 a 300 minutos a la semana.",
    "fuentes": "F11",
    "zona": "optimo",
    "optimo_desde": 30.0,
    "optimo_hasta": 60.0,
}
FUENTE = {
    "clave": "F01",
    "tema": "formacion",
    "referencia": "Lally y otros (2010). How are habits formed.",
    "enlace": "10.1002/ejsp.674",
    "dato": "De 18 a 254 días; mediana 66.",
    "verificada": "Sí",
    "confianza": "Media",
}


class RepoHabitosFalso:
    """Implementa RepositorioHabitos en memoria. Cada hábito recuerda a su dueño (como la RLS)."""

    def __init__(self) -> None:
        self.habitos: dict[UUID, tuple[UUID, Objeto]] = {}  # id -> (dueño, hábito)
        self.consultas: list[ConsultaEvaluacion] = []
        # clave -> recomendación (con activo y orden, como la tabla)
        self.recomendaciones: dict[str, Objeto] = {
            "caminar_rapido": RECOMENDACION | {"activo": True, "orden": 1}
        }
        self.protegidos: dict[UUID, list[date]] = {}  # id de hábito -> días perdonados
        self.guardadas: list[tuple[UUID, str | None]] = []  # (admin, ip) de cada PUT

    def categorias(self, zona: str) -> list[Objeto]:
        unidad = {"unidad": "min", "factor_a_base": 1, "paso": 5, "minimo": 1, "maximo": 1440}
        sub = SUBCATEGORIA | {"unidades": [unidad], "referencia": None}
        return [CATEGORIA | {"subcategorias": [sub]}]

    def evaluar(self, usuario: UsuarioActual, zona: str, consulta: ConsultaEvaluacion) -> Objeto:
        self.consultas.append(consulta)
        return EVALUACION_OPTIMA

    def listar(
        self,
        usuario: UsuarioActual,
        zona: str,
        fecha: date,
        archivados: bool,
        habito_id: UUID | None = None,
    ) -> list[Objeto]:
        visibles = [
            h | {"hoy": {"fecha": fecha, "programado": True, "registro": None}}
            for dueno, h in self.habitos.values()
            if dueno == usuario.id
            and (archivados or h["activo"])
            and (habito_id is None or h["id"] == habito_id)
        ]
        return sorted(visibles, key=lambda h: (h["prioridad"], h["nombre"]))

    def crear(
        self, usuario: UsuarioActual, zona: str, nuevo: NuevoHabito | HabitoDesdeRecomendacion
    ) -> UUID:
        if isinstance(nuevo, HabitoDesdeRecomendacion):  # lo que hace el trigger de la base
            rec = next(
                (r for r in self.recomendaciones.values() if r["id"] == nuevo.recomendacion_id),
                None,
            )
            if rec is None or not rec["activo"]:
                raise RecomendacionNoDisponible("Esa recomendación ya no está disponible")
            datos = {
                "nombre": rec["nombre"],
                "unidad": rec["unidad"],
                "meta": rec["meta"],
                "intencion": rec["momento"],
                "frecuencia": rec["frecuencia"],
                "recomendacion_id": rec["id"],
            }
        else:
            f = nuevo.frecuencia
            datos = {
                "nombre": nuevo.nombre,
                "unidad": nuevo.unidad,
                "meta": float(nuevo.meta),
                "intencion": nuevo.intencion,
                "frecuencia": {
                    "tipo": f.tipo,
                    "dias_semana": f.dias_semana,
                    "veces_semana": f.veces_semana,
                },
                "recomendacion_id": None,
            }
        habito_id = uuid.uuid4()
        self.habitos[habito_id] = (
            usuario.id,
            datos
            | {
                "id": habito_id,
                "nivel": 1,
                "categoria": CATEGORIA,
                "subcategoria": SUBCATEGORIA,
                "prioridad": nuevo.prioridad,
                "escalera_activa": nuevo.escalera_activa,
                "activo": True,
                "fecha_creacion": datetime.now(UTC),
                "racha": {
                    "actual": 0,
                    "maxima": 0,
                    "ultima_fecha": None,
                    "protegida_esta_semana": False,
                },
                "evaluacion": EVALUACION_OPTIMA,
            },
        )
        return habito_id

    def actualizar(
        self, usuario: UsuarioActual, zona: str, habito_id: UUID, cambios: dict[str, Any]
    ) -> bool:
        dueno, h = self.habitos.get(habito_id, (None, {}))
        if dueno != usuario.id:
            return False
        if h.get("recomendacion_id") and {"subcategoria_id", "unidad"} & set(cambios):
            raise HabitoRecomendado("Un hábito recomendado conserva su subcategoría y unidad")
        if "meta" in cambios:  # como sp_cambiar_meta: valida el rango y abre un nivel nuevo
            if not 1 <= cambios["meta"] <= 1440:
                raise ValidacionError("La meta debe estar entre 1 y 1440 min", campo="meta")
            if float(cambios["meta"]) != h["meta"]:
                h["meta"], h["nivel"] = float(cambios["meta"]), h["nivel"] + 1
        if "frecuencia" in cambios:
            f = cambios["frecuencia"]
            h["frecuencia"] = {
                "tipo": f["tipo"],
                "dias_semana": f.get("dias_semana"),
                "veces_semana": f.get("veces_semana"),
            }
        h.update(
            {k: v for k, v in cambios.items() if k not in ("subcategoria_id", "meta", "frecuencia")}
        )
        return True

    def eliminar(self, usuario: UsuarioActual, zona: str, habito_id: UUID, ip: str | None) -> None:
        dueno, _ = self.habitos.get(habito_id, (None, {}))
        if dueno != usuario.id:
            raise NoEncontrado("Hábito no encontrado")
        del self.habitos[habito_id]

    def recomendados(self, zona: str, incluir_inactivas: bool = False) -> list[Objeto]:
        filas = sorted(self.recomendaciones.values(), key=lambda r: (r["orden"], r["nombre"]))
        if incluir_inactivas:
            return filas
        return [
            {k: v for k, v in r.items() if k not in ("activo", "orden")}
            for r in filas
            if r["activo"]
        ]

    def dias_protegidos(
        self, usuario: UsuarioActual, zona: str, habito_id: UUID, desde: date, hasta: date
    ) -> list[date] | None:
        dueno, _ = self.habitos.get(habito_id, (None, {}))
        if dueno != usuario.id:
            return None
        return [d for d in self.protegidos.get(habito_id, []) if desde <= d <= hasta]

    def fuentes(self, zona: str) -> list[Objeto]:
        return [FUENTE]

    def guardar_recomendacion(
        self, admin: UsuarioActual, zona: str, datos: Recomendacion, ip: str | None
    ) -> Objeto:
        self.guardadas.append((admin.id, ip))
        f = datos.frecuencia
        previa = self.recomendaciones.get(datos.clave, {"id": uuid.uuid4()})
        fila = RECOMENDACION | {
            "id": previa["id"],
            "clave": datos.clave,
            "nombre": datos.nombre,
            "unidad": datos.unidad,
            "meta": float(datos.meta),
            "frecuencia": {
                "tipo": f.tipo,
                "dias_semana": f.dias_semana,
                "veces_semana": f.veces_semana,
            },
            "momento": datos.momento,
            "porque": datos.porque,
            "fuentes": datos.fuentes,
            "activo": datos.activo,
            "orden": datos.orden,
        }
        self.recomendaciones[datos.clave] = fila
        return fila


class RepoRegistrosFalso:
    """Implementa RepositorioRegistros en memoria, con las reglas de sp_registrar_checkin.

    Usa los hábitos del repositorio falso de hábitos (mismo dueño, archivado o no).
    La racha falsa es simplemente cuántos días cumplidos hay (la real la calcula la base).
    """

    def __init__(self, habitos: RepoHabitosFalso) -> None:
        self._habitos = habitos
        self.registros: dict[tuple[UUID, date], Objeto] = {}  # (hábito, fecha) -> registro

    def _un_checkin(self, usuario: UsuarioActual, r: NuevoRegistro) -> Objeto:
        dueno, h = self._habitos.habitos.get(r.habito_id, (None, {}))
        if dueno != usuario.id:
            raise NoEncontrado("Hábito no encontrado")
        if not h["activo"]:
            raise HabitoArchivado("El hábito está archivado")
        if r.fecha > date.today() + timedelta(days=1):
            raise FechaFueraDeRango("No se puede registrar una fecha futura")
        otro = next((x for x in self.registros.values() if x["id"] == r.id), None)
        if otro and (otro["habito_id"], otro["fecha"]) != (r.habito_id, r.fecha):
            raise ValidacionError("Ese id ya es de otro check-in", campo="id")
        previo = self.registros.get((r.habito_id, r.fecha))
        self.registros[(r.habito_id, r.fecha)] = {
            "id": previo["id"] if previo else r.id,  # un día = un check-in: se queda el primero
            "habito_id": r.habito_id,
            "fecha": r.fecha,
            "cumplido": r.cumplido,
            "valor": None if r.valor is None else float(r.valor),
            "origen": r.origen,
            "registrado_en": datetime.now(UTC),
        }
        racha = sum(
            1 for x in self.registros.values() if x["habito_id"] == r.habito_id and x["cumplido"]
        )
        return {"id": self.registros[(r.habito_id, r.fecha)]["id"], "racha_actual": racha}

    def registrar(self, usuario: UsuarioActual, zona: str, registro: NuevoRegistro) -> Objeto:
        return self._un_checkin(usuario, registro)

    def _racha(self, habito_id: UUID) -> int:
        return sum(
            1 for x in self.registros.values() if x["habito_id"] == habito_id and x["cumplido"]
        )

    def deshacer(
        self, usuario: UsuarioActual, zona: str, habito_id: UUID, registro_id: UUID
    ) -> int:
        dueno, _ = self._habitos.habitos.get(habito_id, (None, {}))
        if dueno != usuario.id:
            raise NoEncontrado("Hábito no encontrado")
        for clave, x in list(self.registros.items()):
            if x["id"] == registro_id and x["habito_id"] == habito_id:
                del self.registros[clave]
        return self._racha(habito_id)

    def registrar_lote(
        self, usuario: UsuarioActual, zona: str, registros: list[NuevoRegistro | DeshacerRegistro]
    ) -> list[ResultadoRegistro]:
        resultados = []
        for r in registros:
            try:
                if isinstance(r, DeshacerRegistro):
                    racha = self.deshacer(usuario, zona, r.habito_id, r.id)
                else:
                    racha = self._un_checkin(usuario, r)["racha_actual"]
                resultados.append(ResultadoRegistro(r.id, racha))
            except KaizenError as error:
                resultados.append(ResultadoRegistro(r.id, error=error))
        return resultados

    def historial(
        self, usuario: UsuarioActual, zona: str, habito_id: UUID, desde: date, hasta: date
    ) -> list[Objeto] | None:
        dueno, _ = self._habitos.habitos.get(habito_id, (None, {}))
        if dueno != usuario.id:
            return None
        return sorted(
            (x for (h, f), x in self.registros.items() if h == habito_id and desde <= f <= hasta),
            key=lambda x: x["fecha"],
        )


class RepoProgresoFalso:
    """Implementa RepositorioProgreso: regresa los datos que la prueba le ponga."""

    def __init__(self) -> None:
        self.datos_falsos = DatosProgreso(habitos=[], registros=[], oms=None)
        self.pedidos: list[tuple[date, date]] = []  # los rangos que pidió el servicio

    def datos(self, usuario: UsuarioActual, zona: str, desde: date, hasta: date) -> DatosProgreso:
        self.pedidos.append((desde, hasta))
        return self.datos_falsos


class FuenteAnaliticaFalsa:
    """FuenteAnalitica en memoria; con `apagada` simula el HomeLab caído."""

    def __init__(self) -> None:
        self.panel_admin: Objeto | None = None
        self.semanales: dict[tuple[str, str], Objeto] = {}  # (usuario_sdn, semana) -> documento
        self.apagada = False
        self.consultas: list[tuple[str, str]] = []  # los filtros que llegaron a "MongoDB"

    def _revisar(self) -> None:
        if self.apagada:
            raise AnaliticaNoDisponible("MongoDB no responde")

    def panel(self) -> Objeto | None:
        self._revisar()
        return self.panel_admin

    def perspectivas(self, usuario_sdn: str, semana: str) -> Objeto | None:
        self._revisar()
        self.consultas.append((usuario_sdn, semana))
        return self.semanales.get((usuario_sdn, semana))


class FuenteClusterFalsa:
    """FuenteCluster en memoria: `respuesta` es lo que "Patroni" devuelve (None = ningún nodo)."""

    def __init__(self) -> None:
        self.respuesta: Objeto | None = None
        self.consultas = 0

    def estado(self) -> Objeto | None:
        self.consultas += 1
        return self.respuesta


class RepoLaboratorioFalso:
    """Implementa RepositorioLaboratorio: los hábitos activos de cada usuario (como la RLS)."""

    def __init__(self) -> None:
        self.habitos: dict[UUID, list[HabitoLaboratorio]] = {}

    def habitos_activos(self, usuario: UsuarioActual, zona: str) -> list[HabitoLaboratorio]:
        return self.habitos.get(usuario.id, [])


class RepoEscaleraFalso:
    """Implementa RepositorioEscalera en memoria, con las reglas de sp_responder_sugerencia."""

    def __init__(self) -> None:
        self.sugerencias_por_id: dict[UUID, dict[str, Any]] = {}
        self.duenos: dict[UUID, UUID] = {}  # sugerencia -> usuario (lo que revisa la RLS)
        self.niveles: dict[UUID, int] = {}  # habito -> nivel vigente
        self.escaleras: dict[tuple[UUID, UUID], Objeto] = {}  # (usuario, hábito) -> respuesta

    def agregar(self, usuario_id: UUID, **cambios: Any) -> dict[str, Any]:
        habito_id = cambios.pop("habito_id", uuid.uuid4())
        s = {
            "id": uuid.uuid4(),
            "habito_id": habito_id,
            "habito_nombre": "Leer",
            "tipo": "subir",
            "motivo": "cumplimiento_alto",
            "meta_actual": 15.0,
            "meta_propuesta": 17.0,
            "cumplimiento_14d": 92.86,
            "cita": "Bavishi 2016",
            "estado": "pendiente",
            "creada_en": datetime(2026, 11, 29, 9, tzinfo=UTC),
            "resuelta_en": None,
        } | cambios
        self.sugerencias_por_id[s["id"]] = s
        self.duenos[s["id"]] = usuario_id
        self.niveles.setdefault(habito_id, 3)
        return s

    def sugerencias(self, usuario: UsuarioActual, zona: str) -> list[Objeto]:
        return [
            s
            for i, s in self.sugerencias_por_id.items()
            if self.duenos[i] == usuario.id and s["estado"] == "pendiente"
        ]

    def responder(
        self, usuario: UsuarioActual, zona: str, sugerencia_id: UUID, aceptar: bool
    ) -> Objeto:
        s = self.sugerencias_por_id.get(sugerencia_id)
        if s is None or self.duenos[sugerencia_id] != usuario.id:
            raise NoEncontrado("Sugerencia no encontrada")  # KZ004
        if s["estado"] != "pendiente":
            raise SugerenciaResuelta("La sugerencia ya fue resuelta")  # KZ005
        s["estado"] = "aceptada" if aceptar else "rechazada"
        s["resuelta_en"] = datetime.now(UTC)
        if not aceptar:
            return {"estado": "rechazada", "nivel": None, "meta_nueva": None}
        nivel = self.niveles[s["habito_id"]]
        nivel = nivel + 1 if s["tipo"] == "subir" else max(nivel - 1, 1)
        self.niveles[s["habito_id"]] = nivel
        return {"estado": "aceptada", "nivel": nivel, "meta_nueva": s["meta_propuesta"]}

    def escalera(self, usuario: UsuarioActual, zona: str, habito_id: UUID) -> Objeto | None:
        return self.escaleras.get((usuario.id, habito_id))


class RepoSenalesFalso:
    """Implementa RepositorioSenales en memoria: una señal por usuario y día, y el trigger T8."""

    def __init__(self) -> None:
        self.senales: dict[tuple[UUID, date], Objeto] = {}
        self.con_consentimiento: set[UUID] = set()

    def guardar(
        self, usuario: UsuarioActual, zona: str, fecha: date, animo: int, energia: int
    ) -> Objeto:
        if usuario.id not in self.con_consentimiento:
            raise ConsentimientoRequerido("Sin consentimiento de señales")  # KZ008
        senal = {"fecha": fecha, "animo": animo, "energia": energia}
        self.senales[(usuario.id, fecha)] = senal
        return senal

    def consultar(
        self, usuario: UsuarioActual, zona: str, desde: date, hasta: date
    ) -> list[Objeto]:
        return [
            s
            for (dueno, fecha), s in sorted(self.senales.items(), key=lambda par: par[0][1])
            if dueno == usuario.id and desde <= fecha <= hasta
        ]


class RepoCapsulasFalso:
    """Implementa RepositorioCapsulas en memoria, con las reglas de sp_abrir_capsula y T7."""

    def __init__(self) -> None:
        self.habitos: dict[UUID, tuple[UUID, str, bool]] = {}  # id -> (dueño, nombre, activo)
        self.capsulas: dict[UUID, dict[str, Any]] = {}
        self.cifrados: dict[UUID, bytes] = {}  # lo que guarda la columna mensaje_cifrado
        self.rachas: dict[UUID, int] = {}  # hábito -> racha máxima desde que se selló

    def habito(self, usuario_id: UUID, nombre: str = "Tomar agua", activo: bool = True) -> UUID:
        habito_id = uuid.uuid4()
        self.habitos[habito_id] = (usuario_id, nombre, activo)
        return habito_id

    def _vista(self, c: dict[str, Any]) -> Objeto:
        progreso = self.rachas.get(c["habito_id"], 0)
        abierta = c["estado"] == "abierta"
        return {k: v for k, v in c.items() if k != "usuario_id"} | {
            "progreso": progreso,
            "se_puede_abrir": abierta or progreso >= c["racha_objetivo"],
        }

    def crear(self, usuario: UsuarioActual, zona: str, capsula: NuevaCapsula) -> Objeto:
        habito = self.habitos.get(capsula.habito_id)
        if habito is None or habito[0] != usuario.id:
            raise NoEncontrado("Hábito no encontrado")
        if not habito[2]:
            raise HabitoArchivado("El hábito está archivado")
        self.cifrados[capsula.id] = capsula.mensaje_cifrado
        self.capsulas[capsula.id] = {
            "id": capsula.id,
            "usuario_id": usuario.id,
            "habito_id": capsula.habito_id,
            "habito_nombre": habito[1],
            "racha_objetivo": capsula.racha_objetivo,
            "estado": "sellada",
            "tiene_foto": capsula.tiene_foto,
            "creada_en": datetime.now(UTC),
            "abierta_en": None,
        }
        return self._vista(self.capsulas[capsula.id])

    def listar(self, usuario: UsuarioActual, zona: str, estado: str | None) -> list[Objeto]:
        suyas = [c for c in self.capsulas.values() if c["usuario_id"] == usuario.id]
        suyas.sort(key=lambda c: c["creada_en"], reverse=True)
        return [self._vista(c) for c in suyas if estado is None or c["estado"] == estado]

    def abrir(self, usuario: UsuarioActual, zona: str, capsula_id: UUID) -> CapsulaAbierta:
        c = self.capsulas.get(capsula_id)
        if c is None or c["usuario_id"] != usuario.id:
            raise NoEncontrado("Cápsula no encontrada")  # KZ004
        if c["estado"] == "sellada":
            racha = self.rachas.get(c["habito_id"], 0)
            if racha < c["racha_objetivo"]:
                raise CapsulaSellada(racha, c["racha_objetivo"])  # KZ005 de T7
            c["estado"], c["abierta_en"] = "abierta", datetime.now(UTC)
        return CapsulaAbierta(self.cifrados[capsula_id], 1, c["abierta_en"])


class RepoLogrosFalso:
    """Implementa RepositorioLogros: lo que devolvería fn_logros_usuario para cada usuario."""

    def __init__(self) -> None:
        self.por_usuario: dict[UUID, list[Objeto]] = {}

    def logros(self, usuario: UsuarioActual, zona: str) -> list[Objeto]:
        return self.por_usuario.get(usuario.id, [])


class RepoCuentaFalso:
    """Implementa RepositorioCuenta en memoria (una cuenta por usuario, como la RLS)."""

    def __init__(self) -> None:
        self.cuentas: dict[UUID, dict[str, Any]] = {}
        self.sesiones: dict[
            UUID, list[dict[str, Any]]
        ] = {}  # usuario -> [{jti, familia, revocada}]
        self.senales: dict[UUID, int] = {}
        self.exportes: dict[UUID, Objeto] = {}
        self.bitacora: list[tuple[str, str]] = []

    def agregar(self, usuario_id: UUID, **cambios: Any) -> dict[str, Any]:
        cuenta = {
            "id": usuario_id,
            "nombre": "Daniela",
            "email": "daniela@kaizen.test",
            "pais": "MX",
            "region": "MX-NORTE",
            "rol": "usuario",
            "fecha_registro": datetime(2026, 11, 1, 12, tzinfo=UTC),
            "consentimiento_senales_en": None,
            "password_hash": _hash_demo,
            "intentos_fallidos": 0,
            "bloqueado_hasta": None,
        } | cambios
        self.cuentas[usuario_id] = cuenta
        return cuenta

    def cuenta(self, usuario: UsuarioActual, zona: str) -> Objeto | None:
        c = self.cuentas.get(usuario.id)
        if c is None:
            return None
        visibles = {k: v for k, v in c.items() if k not in ("password_hash", "intentos_fallidos")}
        return visibles | {"consentimiento_senales": c["consentimiento_senales_en"] is not None}

    def cambiar_nombre(self, usuario: UsuarioActual, zona: str, nombre: str) -> None:
        self.cuentas[usuario.id]["nombre"] = nombre

    def credenciales(self, usuario: UsuarioActual) -> Credenciales | None:
        c = self.cuentas.get(usuario.id)
        if c is None:
            return None
        return Credenciales(
            c["email"], c["password_hash"], c["intentos_fallidos"], c["bloqueado_hasta"]
        )

    def registrar_fallo(
        self,
        usuario: UsuarioActual,
        intentos: int,
        bloqueado_hasta: datetime | None,
        accion: str,
        ip: str | None,
    ) -> None:
        self.cuentas[usuario.id] |= {
            "intentos_fallidos": intentos,
            "bloqueado_hasta": bloqueado_hasta,
        }
        self.bitacora.append((accion, "fallo"))

    def cambiar_contrasena(self, usuario: UsuarioActual, password_hash: str, ip: str | None) -> int:
        self.cuentas[usuario.id] |= {
            "password_hash": password_hash,
            "intentos_fallidos": 0,
            "bloqueado_hasta": None,
        }
        sesiones = self.sesiones.get(usuario.id, [])
        actual = next((s["familia"] for s in sesiones if s["jti"] == usuario.sesion), None)
        otras = [s for s in sesiones if s["familia"] != actual and not s["revocada"]]
        for s in otras:
            s["revocada"] = True
        return len(otras)

    def consentir_senales(self, usuario: UsuarioActual, zona: str) -> None:
        c = self.cuentas[usuario.id]
        c["consentimiento_senales_en"] = c["consentimiento_senales_en"] or datetime.now(UTC)

    def retirar_senales(self, usuario: UsuarioActual, zona: str) -> int:
        self.cuentas[usuario.id]["consentimiento_senales_en"] = None
        return self.senales.pop(usuario.id, 0)

    def exportar(self, usuario: UsuarioActual, zona: str) -> Objeto:
        return {"cuenta": self.cuenta(usuario, zona)} | self.exportes.get(usuario.id, {})

    def eliminar(self, usuario: UsuarioActual, ip: str | None) -> None:
        del self.cuentas[usuario.id]


class RepoAdminFalso:
    """Implementa RepositorioAdmin: filas como las de v_usuario_admin y las reglas del SP."""

    def __init__(self) -> None:
        self.usuarios_por_id: dict[UUID, dict[str, Any]] = {}
        self.metricas: list[Objeto] = []
        self.categorias = 5
        self.filtros: list[FiltroUsuarios] = []
        self.correos: dict[str, UUID] = {}  # email_hmac -> usuario (directorio_usuarios)
        self.arbol: list[dict[str, Any]] = []  # el catálogo, con inactivas

    def agregar(self, correo: str = "", **cambios: Any) -> dict[str, Any]:
        u = {
            "id": uuid.uuid4(),
            "region": "MX-NORTE",
            "pais": "MX",
            "rol": "usuario",
            "fecha_registro": datetime(2026, 11, 1, 12, tzinfo=UTC)
            + timedelta(minutes=len(self.usuarios_por_id)),
            "nombre_mascara": "D******",
            "email_mascara": "d***@***.test",
            "bloqueado": False,
            "consiente_senales": True,
            "suspendido": False,
            "suspendido_en": None,
            "suspension_motivo": None,
        } | cambios
        self.usuarios_por_id[u["id"]] = u
        if correo:
            self.correos[GeneradorHmac(HMAC_HEX).correo(correo)] = u["id"]
        return u

    def usuarios(self, admin: UsuarioActual, filtro: FiltroUsuarios) -> tuple[list[Objeto], int]:
        self.filtros.append(filtro)
        filas = [
            u
            for u in self.usuarios_por_id.values()
            if (filtro.region is None or u["region"] == filtro.region)
            and (filtro.rol is None or u["rol"] == filtro.rol)
            and (filtro.suspendido is None or u["suspendido"] == filtro.suspendido)
            and (filtro.email_hmac is None or self.correos.get(filtro.email_hmac) == u["id"])
        ]
        filas.sort(key=lambda u: u["fecha_registro"], reverse=True)
        inicio = (filtro.pagina - 1) * filtro.por_pagina
        return filas[inicio : inicio + filtro.por_pagina], len(filas)

    def usuario(self, admin: UsuarioActual, usuario_id: UUID) -> Objeto | None:
        return self.usuarios_por_id.get(usuario_id)

    def suspender(
        self,
        admin: UsuarioActual,
        usuario_id: UUID,
        suspender: bool,
        motivo: str | None,
        ip: str | None,
    ) -> None:
        u = self.usuarios_por_id.get(usuario_id)
        if u is None:
            raise NoEncontrado("Usuario no encontrado")  # KZ004
        if u["rol"] == "admin":
            raise RolInsuficiente("A un administrador solo lo suspende el DBA")  # KZ010
        u |= {
            "suspendido": suspender,
            "suspendido_en": datetime.now(UTC) if suspender else None,
            "suspension_motivo": motivo if suspender else None,
        }

    def metricas_region(self, admin: UsuarioActual) -> list[Objeto]:
        return self.metricas

    def categorias_activas(self, admin: UsuarioActual) -> int:
        return self.categorias

    # ---- catálogo (las reglas de los sp_admin_*)

    def _categoria_de(self, categoria_id: UUID) -> dict[str, Any]:
        cat = next((c for c in self.arbol if c["id"] == categoria_id), None)
        if cat is None:
            raise NoEncontrado("Categoría no encontrada")  # KZ004
        return cat

    def _subcategoria_de(self, subcategoria_id: UUID) -> dict[str, Any]:
        for cat in self.arbol:
            for sub in cat["subcategorias"]:
                if sub["id"] == subcategoria_id:
                    return dict(sub)
        raise NoEncontrado("Subcategoría no encontrada")

    def _sin_repetir(self, nombre: str, nombres: list[str]) -> None:
        if nombre.lower() in (n.lower() for n in nombres):
            raise NombreDuplicado("Ya existe con ese nombre")  # KZ013

    def catalogo(self, admin: UsuarioActual) -> list[Objeto]:
        return self.arbol

    def crear_categoria(self, admin: UsuarioActual, nombre: str, ip: str | None) -> Objeto:
        self._sin_repetir(nombre, [c["nombre"] for c in self.arbol])
        cat = {
            "id": uuid.uuid4(),
            "clave": nombre.lower(),
            "nombre": nombre,
            "color": "#495057",
            "icono": "category",
            "activa": True,
            "subcategorias": [],
        }
        self.arbol.append(cat)
        return {"id": cat["id"], "nombre": nombre, "activa": True}

    def actualizar_categoria(
        self,
        admin: UsuarioActual,
        categoria_id: UUID,
        nombre: str | None,
        activa: bool | None,
        ip: str | None,
    ) -> Objeto:
        cat = self._categoria_de(categoria_id)
        if nombre is not None:
            self._sin_repetir(nombre, [c["nombre"] for c in self.arbol if c is not cat])
            cat["nombre"] = nombre
        if activa is not None:
            cat["activa"] = activa
        return {"id": cat["id"], "nombre": cat["nombre"], "activa": cat["activa"]}

    def crear_subcategoria(
        self,
        admin: UsuarioActual,
        categoria_id: UUID,
        nombre: str,
        sentido: str,
        unidades: list[str],
        ip: str | None,
    ) -> Objeto:
        cat = self._categoria_de(categoria_id)
        self._sin_repetir(nombre, [s["nombre"] for s in cat["subcategorias"]])
        sub = {
            "id": uuid.uuid4(),
            "clave": nombre.lower(),
            "nombre": nombre,
            "icono": "category",
            "sentido": sentido,
            "activa": True,
            "unidades": [
                {"unidad": u, "factor_a_base": None, "paso": 1, "minimo": 1, "maximo": 1000000}
                for u in unidades
            ],
            "referencia": None,
        }
        cat["subcategorias"].append(sub)
        return sub

    def actualizar_subcategoria(
        self,
        admin: UsuarioActual,
        subcategoria_id: UUID,
        nombre: str | None,
        activa: bool | None,
        ip: str | None,
    ) -> Objeto:
        self._subcategoria_de(subcategoria_id)
        for cat in self.arbol:
            for sub in cat["subcategorias"]:
                if sub["id"] == subcategoria_id:
                    if nombre is not None:
                        sub["nombre"] = nombre
                    if activa is not None:
                        sub["activa"] = activa
                    return sub
        raise NoEncontrado("Subcategoría no encontrada")  # pragma: no cover

    def guardar_referencia(
        self, admin: UsuarioActual, subcategoria_id: UUID, referencia: Objeto, ip: str | None
    ) -> Objeto:
        sub = self._subcategoria_de(subcategoria_id)
        base = [u for u in sub["unidades"] if u["factor_a_base"] == 1]
        if referencia["unidad_base"] not in [u["unidad"] for u in base]:
            raise ValidacionError("La unidad base debe ser una unidad con factor 1")  # KZ011
        for cat in self.arbol:
            for s in cat["subcategorias"]:
                if s["id"] == subcategoria_id:
                    s["referencia"] = referencia
        return referencia


class Reloj:
    """Reloj controlable para probar el bloqueo de 15 minutos sin esperar."""

    def __init__(self) -> None:
        self.ahora = datetime.now(UTC)

    def __call__(self) -> datetime:
        return self.ahora


@pytest.fixture
def repo() -> RepoFalso:
    return RepoFalso()


@pytest.fixture
def reloj() -> Reloj:
    return Reloj()


@pytest.fixture
def emisor() -> EmisorTokens:
    return EmisorTokens(SEMILLA, "kaizen-test")


@pytest.fixture
def correos() -> EnviadorFalso:
    return EnviadorFalso()


@pytest.fixture
def servicio(
    repo: RepoFalso, reloj: Reloj, emisor: EmisorTokens, correos: EnviadorFalso
) -> ServicioAutenticacion:
    return ServicioAutenticacion(
        repo,
        _hasher,
        GeneradorHmac(HMAC_HEX),
        emisor,
        reloj,
        enviador=correos,
        url_restablecer="https://kaizen.test/restablecer",
    )


@pytest.fixture
def repo_habitos() -> RepoHabitosFalso:
    return RepoHabitosFalso()


@pytest.fixture
def servicio_habitos(repo_habitos: RepoHabitosFalso, reloj: Reloj) -> ServicioHabitos:
    return ServicioHabitos(repo_habitos, reloj)


@pytest.fixture
def repo_registros(repo_habitos: RepoHabitosFalso) -> RepoRegistrosFalso:
    return RepoRegistrosFalso(repo_habitos)


@pytest.fixture
def servicio_registros(repo_registros: RepoRegistrosFalso) -> ServicioRegistros:
    return ServicioRegistros(repo_registros)


@pytest.fixture
def repo_progreso() -> RepoProgresoFalso:
    return RepoProgresoFalso()


@pytest.fixture
def servicio_progreso(repo_progreso: RepoProgresoFalso) -> ServicioProgreso:
    return ServicioProgreso(repo_progreso)


@pytest.fixture
def fuente_cluster() -> FuenteClusterFalsa:
    return FuenteClusterFalsa()


@pytest.fixture
def fuente_analitica() -> FuenteAnaliticaFalsa:
    return FuenteAnaliticaFalsa()


@pytest.fixture
def repo_laboratorio() -> RepoLaboratorioFalso:
    return RepoLaboratorioFalso()


@pytest.fixture
def servicio_analitica(
    fuente_analitica: FuenteAnaliticaFalsa, repo_laboratorio: RepoLaboratorioFalso, reloj: Reloj
) -> ServicioAnalitica:
    return ServicioAnalitica(fuente_analitica, repo_laboratorio, GeneradorHmac(HMAC_HEX), reloj)


@pytest.fixture
def repo_escalera() -> RepoEscaleraFalso:
    return RepoEscaleraFalso()


@pytest.fixture
def repo_senales() -> RepoSenalesFalso:
    return RepoSenalesFalso()


@pytest.fixture
def repo_capsulas() -> RepoCapsulasFalso:
    return RepoCapsulasFalso()


@pytest.fixture
def repo_logros() -> RepoLogrosFalso:
    return RepoLogrosFalso()


@pytest.fixture
def repo_cuenta() -> RepoCuentaFalso:
    return RepoCuentaFalso()


@pytest.fixture
def repo_admin() -> RepoAdminFalso:
    return RepoAdminFalso()


@pytest.fixture
def servicios(
    servicio: ServicioAutenticacion,
    servicio_habitos: ServicioHabitos,
    servicio_registros: ServicioRegistros,
    servicio_progreso: ServicioProgreso,
    servicio_analitica: ServicioAnalitica,
    repo_escalera: RepoEscaleraFalso,
    repo_senales: RepoSenalesFalso,
    repo_capsulas: RepoCapsulasFalso,
    repo_logros: RepoLogrosFalso,
    repo_cuenta: RepoCuentaFalso,
    repo_admin: RepoAdminFalso,
    fuente_cluster: FuenteClusterFalsa,
    reloj: Reloj,
) -> Servicios:
    return Servicios(
        auth=servicio,
        habitos=servicio_habitos,
        registros=servicio_registros,
        progreso=servicio_progreso,
        analitica=servicio_analitica,
        escalera=ServicioEscalera(repo_escalera),
        senales=ServicioSenales(repo_senales, reloj),
        capsulas=ServicioCapsulas(repo_capsulas, CifradorCapsulas(bytes(range(32)))),
        logros=ServicioLogros(repo_logros),
        cuenta=ServicioCuenta(repo_cuenta, _hasher, CifradorCapsulas(bytes(range(32))), reloj),
        admin=ServicioAdmin(
            repo_admin, GeneradorHmac(HMAC_HEX), servicio_analitica, fuente_cluster, reloj
        ),
    )


@pytest.fixture
def cliente(servicios: Servicios, emisor: EmisorTokens) -> TestClient:
    return TestClient(construir_app(servicios, emisor, revisar_base=lambda: True))


@pytest.fixture
def usuario_id() -> UUID:
    return uuid.uuid4()


@pytest.fixture
def cabeceras(emisor: EmisorTokens, usuario_id: UUID) -> dict[str, str]:
    """Cabecera Authorization con un token de acceso válido (como el que da el login)."""
    par = emisor.emitir_par(usuario_id, "MX-NORTE", "usuario")
    return {"Authorization": f"Bearer {par.acceso}"}


@pytest.fixture
def cabeceras_admin(emisor: EmisorTokens) -> dict[str, str]:
    par = emisor.emitir_par(uuid.uuid4(), "MX-CENTRO-SUR", "admin")
    return {"Authorization": f"Bearer {par.acceso}"}
