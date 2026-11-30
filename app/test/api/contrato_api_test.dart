@Tags(['api'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/data/repositories/admin/admin_repository_api.dart';
import 'package:kaizen/data/repositories/auth/auth_repository_api.dart';
import 'package:kaizen/data/repositories/capsulas/capsulas_repository_api.dart';
import 'package:kaizen/data/repositories/categorias/categorias_repository_api.dart';
import 'package:kaizen/data/repositories/cuenta/cuenta_repository_api.dart';
import 'package:kaizen/data/repositories/escalera/escalera_repository_api.dart';
import 'package:kaizen/data/repositories/habitos/habitos_repository_api.dart';
import 'package:kaizen/data/repositories/laboratorio/laboratorio_repository_api.dart';
import 'package:kaizen/data/repositories/logros/logros_repository_api.dart';
import 'package:kaizen/data/repositories/progreso/progreso_repository_api.dart';
import 'package:kaizen/data/repositories/registros/registros_repository_api.dart';
import 'package:kaizen/data/repositories/senales/senales_repository_api.dart';
import 'package:kaizen/data/services/almacen_seguro.dart';
import 'package:kaizen/data/services/api/cliente_api.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/data/services/api/interceptor_zona_horaria.dart';
import 'package:kaizen/data/services/gestor_tokens.dart';
import 'package:kaizen/domain/models/admin.dart';
import 'package:kaizen/domain/models/capsula.dart';
import 'package:kaizen/domain/models/frecuencia.dart';
import 'package:kaizen/domain/models/habito.dart';
import 'package:kaizen/domain/models/laboratorio.dart';
import 'package:kaizen/domain/models/progreso.dart';
import 'package:kaizen/domain/models/registro.dart';
import 'package:kaizen/domain/models/sesion.dart';
import 'package:kaizen/utils/fechas.dart';
import 'package:kaizen/utils/result.dart';
import 'package:uuid/uuid.dart';

/// Paso 18 · la app contra la **API real** (`main` del backend), endpoint por endpoint, con los mismos repositorios
/// `_api` que usa la app. No corre con el resto de las pruebas: necesita una API levantada y sus cuentas de prueba.
///
/// ```bash
/// KAIZEN_API_URL=http://127.0.0.1:8000/api/v1 KAIZEN_API_CONTRASENA='…' flutter test --tags api test/api
/// ```
///
/// Contra el entorno local (`entorno_local_backend` + `backend/docker-compose.yml`); la contraseña es la
/// `KAIZEN_DEMO_PASSWORD` de desarrollo de su `.env`. Nunca contra producción: crea y borra datos.
final String? _url = Platform.environment['KAIZEN_API_URL'];
final String _contrasena = Platform.environment['KAIZEN_API_CONTRASENA'] ?? '';

/// Lo que la app usaría en una sesión.
class _Sesion {
  _Sesion(String url) : tokens = GestorTokens(AlmacenEnMemoria()) {
    api = ClienteApi(
      baseUrl: url,
      tokens: tokens,
      zonaHoraria: ProveedorZonaHoraria(
        respaldo: 'America/Mexico_City',
        leerDelSistema: () async => 'America/Mexico_City',
      ),
    );
    auth = AuthRepositoryApi(api);
    tokens.renovador = auth.renovar;
  }

  final GestorTokens tokens;
  late final ClienteApi api;
  late final AuthRepositoryApi auth;
  late final categorias = CategoriasRepositoryApi(api);
  late final habitos = HabitosRepositoryApi(api);
  late final registros = RegistrosRepositoryApi(api);
  late final progreso = ProgresoRepositoryApi(api);
  late final escalera = EscaleraRepositoryApi(api);
  late final senales = SenalesRepositoryApi(api);
  late final laboratorio = LaboratorioRepositoryApi(api);
  late final capsulas = CapsulasRepositoryApi(api);
  late final logros = LogrosRepositoryApi(api);
  late final cuenta = CuentaRepositoryApi(api);
  late final admin = AdminRepositoryApi(api);

  Future<void> entrar(String email, [String? contrasena]) async {
    final t = _ok(await auth.entrar(email: email, contrasena: contrasena ?? _contrasena), 'login $email');
    await tokens.guardar(t);
  }
}

/// El valor de un `Result`, o la prueba falla diciendo qué endpoint y qué error.
T _ok<T>(Result<T> r, String que) => switch (r) {
  Exito(:final valor) => valor,
  Fallo(:final error) => fail(
    '$que → ${error.tipo.name} (HTTP ${error.status}): ${error.problema?.detail ?? ''} '
    '${error.problema?.errores.map((e) => '${e.campo}: ${e.detalle}').join('; ') ?? ''}',
  ),
};

TipoError? _tipo(Result<Object?> r) => r.errorONulo?.tipo;

void main() {
  final hoy = Fechas.soloFecha(DateTime.now());
  const uuid = Uuid();

  group('API real', skip: _url == null ? 'Define KAIZEN_API_URL (y KAIZEN_API_CONTRASENA) para correrlas' : null, () {
    late _Sesion demo;

    setUpAll(() async {
      demo = _Sesion(_url!);
      await demo.entrar('demo@kaizen.test');
    });

    test('auth: credenciales inválidas, cuenta suspendida, renovar y salir', () async {
      final s = _Sesion(_url!);
      expect(
        _tipo(await s.auth.entrar(email: 'demo@kaizen.test', contrasena: 'no-es-esta-contrasena')),
        TipoError.credencialesInvalidas,
      );
      expect(
        _tipo(await s.auth.entrar(email: 'suspendido@kaizen.test', contrasena: _contrasena)),
        TipoError.cuentaSuspendida,
      );
      await s.entrar('latam@kaizen.test');
      final renovacion = (await s.tokens.tokenRenovacion())!;
      final nuevos = _ok(await s.auth.renovar(renovacion), 'renovar');
      expect(nuevos.usuario.region, 'LATAM');
      _ok(await s.auth.salir(nuevos.tokenRenovacion), 'salir');
      expect(_tipo(await s.auth.renovar(nuevos.tokenRenovacion)), isNotNull, reason: 'el token ya no sirve');
    });

    test('catálogo y fuentes', () async {
      final cats = _ok(await demo.categorias.listar(), 'GET /categorias');
      expect(cats, hasLength(5));
      expect(cats.expand((c) => c.subcategorias), hasLength(22));
      expect(cats.expand((c) => c.subcategorias).where((s) => s.referencia != null), isNotEmpty);
      final fuentes = _ok(await demo.categorias.fuentes(), 'GET /fuentes');
      expect(fuentes, hasLength(58));
    });

    test('hábitos: listar, detalle, recomendados, crear, editar meta y frecuencia, KZ019, eliminar', () async {
      final lista = _ok(await demo.habitos.listar(fecha: hoy), 'GET /habitos');
      expect(lista, isNotEmpty);
      _ok(await demo.habitos.obtener(lista.first.id, fecha: hoy), 'GET /habitos/{id}');
      _ok(
        await demo.habitos.diasProtegidos(lista.first.id, desde: hoy.subtract(const Duration(days: 30)), hasta: hoy),
        'GET /habitos/{id}/protegidos',
      );
      final recomendados = _ok(await demo.habitos.recomendados(), 'GET /habitos/recomendados');
      expect(recomendados, hasLength(100));

      final rec = recomendados.firstWhere(
        (r) => r.clave.contains('leer') || r.nombre.contains('Leer'),
        orElse: () => recomendados.first,
      );
      final desdeRec = _ok(await demo.habitos.crearRecomendado(rec.id), 'POST /habitos (recomendado)');
      expect(
        _tipo(await demo.habitos.actualizar(desdeRec.id, const CambiosHabito(unidad: 'zz'))),
        anyOf(TipoError.habitoRecomendado, TipoError.validacion, TipoError.unidadNoPermitida),
      );
      _ok(await demo.habitos.eliminar(desdeRec.id), 'DELETE /habitos/{id} (recomendado)');

      final cats = _ok(await demo.categorias.listar(), 'GET /categorias');
      final pasos = cats.expand((c) => c.subcategorias).firstWhere((s) => s.clave == 'pasos');
      final nuevo = _ok(
        await demo.habitos.crear(
          NuevoHabito(
            nombre: 'Caminar (prueba ${Random().nextInt(9999)})',
            subcategoriaId: pasos.id,
            frecuencia: const Diaria(),
            meta: 6000,
            unidad: pasos.unidades.first.unidad,
          ),
        ),
        'POST /habitos',
      );
      final editado = _ok(
        await demo.habitos.actualizar(nuevo.id, const CambiosHabito(meta: 6500, frecuencia: NPorSemana(5))),
        'PATCH /habitos/{id} (meta y frecuencia)',
      );
      expect(editado.meta, 6500);
      expect(editado.frecuencia, const NPorSemana(5));
      _ok(await demo.habitos.escalera(nuevo.id), 'GET /habitos/{id}/escalera');
      _ok(await demo.habitos.eliminar(nuevo.id), 'DELETE /habitos/{id}');
      expect(_tipo(await demo.habitos.obtener(nuevo.id, fecha: hoy)), TipoError.noEncontrado);
    });

    test('check-ins: registrar, idempotente, deshacer, lote con deshacer, historial', () async {
      final h = _ok(await demo.habitos.listar(fecha: hoy), 'GET /habitos').first;
      final id = uuid.v4();
      final r = NuevoRegistro(id: id, habitoId: h.id, fecha: hoy, cumplido: true, origen: OrigenRegistro.manual);
      final uno = _ok(await demo.registros.registrar(r), 'POST /registros');
      final otra = _ok(await demo.registros.registrar(r), 'POST /registros (reenvío)');
      expect(otra.rachaActual, uno.rachaActual, reason: 'idempotente');
      _ok(await demo.registros.deshacer(r), 'DELETE /habitos/{id}/registros/{id}');

      final ayer = hoy.subtract(const Duration(days: 1));
      final lote = _ok(
        await demo.registros.registrarLote([
          NuevoRegistro(id: uuid.v4(), habitoId: h.id, fecha: hoy, cumplido: true, origen: OrigenRegistro.offline),
          NuevoRegistro(
            id: id,
            habitoId: h.id,
            fecha: ayer,
            cumplido: true,
            origen: OrigenRegistro.offline,
            deshacer: true,
          ),
        ]),
        'POST /registros/lote',
      );
      expect(lote.resultados, hasLength(2));
      _ok(
        await demo.habitos.registros(h.id, desde: hoy.subtract(const Duration(days: 30)), hasta: hoy),
        'GET /habitos/{id}/registros',
      );
    });

    test('Escalera: las sugerencias pendientes de Lucía y responder una (Mantener)', () async {
      final s = _Sesion(_url!);
      await s.entrar('latam@kaizen.test');
      final pendientes = _ok(await s.escalera.sugerencias(), 'GET /escalera/sugerencias');
      if (pendientes.isEmpty) {
        // El poblador le deja sugerencias pendientes; si ya se respondieron en otra corrida, no hay qué responder.
        markTestSkipped('Lucía ya no tiene sugerencias pendientes (se respondieron en una corrida anterior)');
        return;
      }
      final r = _ok(await s.escalera.responder(pendientes.first.id, aceptar: false), 'POST …/respuesta');
      expect(r.estado.name, 'rechazada');
      expect(_tipo(await s.escalera.responder(pendientes.first.id, aceptar: true)), TipoError.sugerenciaResuelta);
    });

    test('progreso: semana, mes y año (con nulos en los días que no llegan)', () async {
      for (final p in Periodo.values) {
        final pr = _ok(await demo.progreso.obtener(p, fecha: hoy), 'GET /progreso?periodo=${p.name}');
        expect(pr.porDia, isNotEmpty, reason: p.name);
      }
    });

    test('Escalera, señales, Laboratorio, cápsulas y logros (PRs #70–#72)', () async {
      _ok(await demo.escalera.sugerencias(), 'GET /escalera/sugerencias');
      _ok(await demo.senales.guardar(Senal(fecha: hoy, animo: 4, energia: 3)), 'POST /senales');
      final senales = _ok(
        await demo.senales.listar(desde: hoy.subtract(const Duration(days: 30)), hasta: hoy),
        'GET /senales',
      );
      expect(senales.where((s) => s.fecha == hoy), isNotEmpty);
      final lab = await demo.laboratorio.perspectivas();
      expect(
        lab.esExito || _tipo(lab) == TipoError.analiticaNoDisponible,
        isTrue,
        reason: 'ok, o 503 si el ETL no ha corrido',
      );

      final h = _ok(await demo.habitos.listar(fecha: hoy), 'GET /habitos').first;
      final capsulas = _ok(await demo.capsulas.listar(), 'GET /capsulas');
      final nueva = _ok(
        await demo.capsulas.crear(
          NuevaCapsula(habitoId: h.id, mensaje: 'Prueba del Paso 18 ✨', rachaObjetivo: 66, tieneFoto: false),
        ),
        'POST /capsulas',
      );
      expect(_tipo(await demo.capsulas.abrir(nueva.id)), TipoError.capsulaSellada);
      expect(_ok(await demo.capsulas.listar(), 'GET /capsulas').length, capsulas.length + 1);
      final logros = _ok(await demo.logros.listar(), 'GET /logros');
      expect(logros, hasLength(10));
    });

    test(
      'cuenta (ARCO): ver, nombre, consentimiento, exportar; registro, contraseña y eliminar con una cuenta nueva',
      () async {
        final c = _ok(await demo.cuenta.obtener(), 'GET /cuenta');
        expect(c.email, 'demo@kaizen.test');
        _ok(await demo.cuenta.cambiarNombre(c.nombre), 'PATCH /cuenta');
        final datos = _ok(await demo.cuenta.exportarDatos(), 'GET /cuenta/datos');
        expect(datos.keys, containsAll(['cuenta', 'habitos']));

        final s = _Sesion(_url!);
        final correo = 'paso18.${DateTime.now().millisecondsSinceEpoch}@kaizen.test';
        const contrasena = 'una frase larga de prueba 2026';
        final t = _ok(
          await s.auth.registrar(
            SolicitudRegistro(
              nombre: 'Prueba Paso 18',
              email: correo,
              contrasena: contrasena,
              pais: 'MX',
              estado: 'AGU',
              aceptaAviso: true,
              consienteSenales: true,
            ),
          ),
          'POST /auth/registro',
        );
        await s.tokens.guardar(t);
        final r = _ok(await s.cuenta.cambiarConsentimiento(senales: false), 'PUT /cuenta/consentimientos');
        expect(r.senalesBorradas, 0);
        expect(
          _tipo(await s.cuenta.cambiarContrasena(actual: 'no-es-esta', nueva: 'otra frase larga 2026')),
          TipoError.credencialesInvalidas,
        );
        _ok(
          await s.cuenta.cambiarContrasena(actual: contrasena, nueva: 'otra frase larga 2026'),
          'PUT /cuenta/contrasena',
        );
        _ok(await s.auth.recuperar(correo), 'POST /auth/recuperar');
        expect(
          _tipo(await s.auth.restablecer(token: 'un-token-que-no-existe-0123456789', nueva: 'otra frase larga 2027')),
          TipoError.enlaceInvalido,
          reason: 'POST /auth/restablecer con un enlace que no existe',
        );
        _ok(await s.cuenta.eliminar(contrasena: 'otra frase larga 2026'), 'DELETE /cuenta');
        expect(
          _tipo(await s.auth.entrar(email: correo, contrasena: 'otra frase larga 2026')),
          TipoError.credencialesInvalidas,
        );
      },
    );

    test(
      'admin: un usuario normal recibe 403; el admin ve usuarios, métricas, catálogo, suspende y reactiva',
      () async {
        expect(_tipo(await demo.admin.metricas()), TipoError.rolInsuficiente);
        final a = _Sesion(_url!);
        await a.entrar('admin@kaizen.test');
        final pagina = _ok(await a.admin.usuarios(const FiltroUsuarios(porPagina: 8)), 'GET /admin/usuarios');
        expect(pagina.elementos, hasLength(8));
        expect(pagina.elementos.every((u) => u.emailMascara.contains('***')), isTrue);
        final exacto = _ok(
          await a.admin.usuarios(const FiltroUsuarios(email: 'latam@kaizen.test')),
          'GET /admin/usuarios?email=',
        );
        expect(exacto.total, 1);
        _ok(await a.admin.metricas(), 'GET /admin/metricas');
        final cats = _ok(await a.admin.categorias(), 'GET /admin/categorias');
        expect(cats.expand((c) => c.subcategorias), hasLength(22));

        final latam = exacto.elementos.single;
        expect(_tipo(await a.admin.cambiarSuspension(latam.id, suspendido: true, motivo: 'no')), TipoError.validacion);
        expect(
          _ok(
            await a.admin.cambiarSuspension(latam.id, suspendido: true, motivo: 'Prueba del Paso 18'),
            'PATCH suspender',
          ).suspendido,
          isTrue,
        );
        expect(
          _ok(await a.admin.cambiarSuspension(latam.id, suspendido: false), 'PATCH reactivar').suspendido,
          isFalse,
        );

        final pasos = cats.expand((c) => c.subcategorias).firstWhere((s) => s.clave == 'pasos');
        expect(
          _ok(await a.admin.actualizarSubcategoria(pasos.id, activa: false), 'PATCH /admin/subcategorias').activa,
          isFalse,
        );
        _ok(await a.admin.actualizarSubcategoria(pasos.id, activa: true), 'PATCH /admin/subcategorias (reactivar)');

        final nombre = 'Música ${DateTime.now().millisecondsSinceEpoch % 100000}';
        final creada = _ok(await a.admin.crearCategoria(nombre), 'POST /admin/categorias');
        expect(_tipo(await a.admin.crearCategoria(nombre)), TipoError.nombreDuplicado);
        expect(
          _ok(await a.admin.actualizarCategoria(creada.id, activa: false), 'PATCH /admin/categorias/{id}').activa,
          isFalse,
        );

        final analitica = await a.admin.analitica();
        expect(analitica.esExito || _tipo(analitica) == TipoError.analiticaNoDisponible, isTrue);
        final cluster = await a.admin.cluster();
        expect(cluster.esExito || _tipo(cluster) == TipoError.servicioNoDisponible, isTrue);
      },
    );
  });
}
