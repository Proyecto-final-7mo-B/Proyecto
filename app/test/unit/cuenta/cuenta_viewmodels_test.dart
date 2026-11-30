import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/repositories/cuenta/cuenta_repository.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/data/services/exportar/exportar_plataforma_io.dart';
import 'package:kaizen/data/services/exportar/servicio_exportar.dart';
import 'package:kaizen/data/services/servicio_sesion.dart';
import 'package:kaizen/domain/models/usuario.dart';
import 'package:kaizen/routing/estado_sesion.dart';
import 'package:kaizen/ui/cuenta/view_models/perfil_viewmodel.dart';
import 'package:kaizen/ui/cuenta/view_models/privacidad_viewmodel.dart';
import 'package:kaizen/utils/paises_estados.dart';
import 'package:kaizen/utils/result.dart';

final DateTime _ahora = DateTime(2026, 11, 25, 9, 30);

const CatalogoRegiones _catalogo = CatalogoRegiones(
  paises: [
    Pais(codigo: 'MX', nombre: 'México', requiereEstado: true),
    Pais(codigo: 'AR', nombre: 'Argentina', requiereEstado: false, region: 'LATAM'),
  ],
  estadosMx: [],
);

/// La cuenta no responde (sin red).
class _CuentaSinRed implements CuentaRepository {
  @override
  Future<Result<Cuenta>> obtener() async => const Result.fallo(ErrorApp(TipoError.sinConexion));

  @override
  Future<Result<Map<String, dynamic>>> exportarDatos() async => const Result.fallo(ErrorApp(TipoError.sinConexion));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late DatosDemo datos;
  late Dependencias d;

  setUp(() {
    datos = DatosDemo(reloj: () => _ahora)..usuarioActual = 'u-demo';
    d = Dependencias.fake(datos: datos);
  });

  group('PerfilViewModel', () {
    test('carga la cuenta de Daniela con el nombre del país y de la región', () async {
      final vm = PerfilViewModel(cuenta: d.cuenta, catalogo: _catalogo);
      await vm.cargar.ejecutar();
      expect(vm.cuenta!.nombre, 'Daniela Demo');
      expect(vm.cuenta!.email, 'demo@kaizen.test');
      expect(vm.nombrePais, 'México');
      expect(vm.nombreRegionCuenta, 'MX Norte');
    });

    test('sin catálogo, el país se muestra con su código', () async {
      final vm = PerfilViewModel(cuenta: d.cuenta);
      await vm.cargar.ejecutar();
      expect(vm.nombrePais, 'MX');
    });

    test('sin red: error y sin cuenta', () async {
      final vm = PerfilViewModel(cuenta: _CuentaSinRed());
      await vm.cargar.ejecutar();
      expect(vm.cuenta, isNull);
      expect(vm.cargar.error!.tipo, TipoError.sinConexion);
    });

    test('puedeGuardarNombre: válido (1–80) y distinto del actual', () async {
      final vm = PerfilViewModel(cuenta: d.cuenta);
      expect(vm.puedeGuardarNombre('Dani'), isFalse, reason: 'aún no carga la cuenta');
      await vm.cargar.ejecutar();
      expect(vm.puedeGuardarNombre('Daniela Demo'), isFalse, reason: 'el mismo');
      expect(vm.puedeGuardarNombre('  Daniela Demo  '), isFalse, reason: 'el mismo con espacios');
      expect(vm.puedeGuardarNombre(''), isFalse);
      expect(vm.puedeGuardarNombre('x' * 81), isFalse);
      expect(vm.puedeGuardarNombre('Dani'), isTrue);
    });

    test('guardar el nombre: lo recorta, avisa a la sesión y queda en el servidor', () async {
      String? avisado;
      final vm = PerfilViewModel(cuenta: d.cuenta, alCambiarNombre: (n) async => avisado = n);
      await vm.cargar.ejecutar();
      await vm.guardarNombre.ejecutar('  Dani Contreras ');
      expect(vm.guardarNombre.completado, isTrue);
      expect(vm.cuenta!.nombre, 'Dani Contreras');
      expect(avisado, 'Dani Contreras');
      expect((await d.cuenta.obtener()).valorONulo!.nombre, 'Dani Contreras');
    });

    test('un nombre inválido da 422 y no avisa a la sesión', () async {
      var avisos = 0;
      final vm = PerfilViewModel(cuenta: d.cuenta, alCambiarNombre: (_) async => avisos++);
      await vm.cargar.ejecutar();
      await vm.guardarNombre.ejecutar('x' * 81);
      expect(vm.guardarNombre.error!.tipo, TipoError.validacion);
      expect(vm.guardarNombre.error!.errorDe('nombre'), isNotNull);
      expect(vm.cuenta!.nombre, 'Daniela Demo');
      expect(avisos, 0);
    });

    test(
      'cambiar la contraseña: la actual incorrecta da 401; la correcta cambia y se puede entrar con la nueva',
      () async {
        final vm = PerfilViewModel(cuenta: d.cuenta);
        await vm.cambiarContrasena.ejecutar((actual: 'no-es-esta', nueva: 'una frase larga y nueva 2026'));
        expect(vm.cambiarContrasena.error!.tipo, TipoError.credencialesInvalidas);
        await vm.cambiarContrasena.ejecutar((actual: DatosDemo.contrasenaDemo, nueva: 'corta'));
        expect(vm.cambiarContrasena.error!.tipo, TipoError.validacion, reason: 'menos de 18');
        await vm.cambiarContrasena.ejecutar((actual: DatosDemo.contrasenaDemo, nueva: 'una frase larga y nueva 2026'));
        expect(vm.cambiarContrasena.completado, isTrue);
        expect(
          (await d.auth.entrar(email: 'demo@kaizen.test', contrasena: 'una frase larga y nueva 2026')).esExito,
          isTrue,
        );
        expect((await d.auth.entrar(email: 'demo@kaizen.test', contrasena: DatosDemo.contrasenaDemo)).esExito, isFalse);
      },
    );
  });

  group('PrivacidadViewModel', () {
    late ServicioExportarEnMemoria exportador;

    PrivacidadViewModel crear({CuentaRepository? cuenta}) =>
        PrivacidadViewModel(cuenta: cuenta ?? d.cuenta, exportador: exportador);

    setUp(() => exportador = ServicioExportarEnMemoria());

    test('carga el consentimiento de la señal', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.consiente, isTrue);
      expect(vm.cuenta!.consentimientoSenalesEn, isNotNull);
    });

    test('retirar el consentimiento borra las señales y dice cuántas; activarlo de nuevo no borra nada', () async {
      final antes = datos.senales['u-demo']!.length;
      expect(antes, greaterThan(0));
      final vm = crear();
      await vm.cargar.ejecutar();
      await vm.cambiarConsentimiento.ejecutar(false);
      expect(vm.cambiarConsentimiento.resultado!.valorONulo!.senalesBorradas, antes);
      expect(vm.consiente, isFalse);
      expect(vm.cuenta!.consentimientoSenalesEn, isNull);
      expect(datos.senales['u-demo'], isNull);

      await vm.cambiarConsentimiento.ejecutar(true);
      expect(vm.cambiarConsentimiento.resultado!.valorONulo!.senalesBorradas, 0);
      expect(vm.consiente, isTrue);
      expect(vm.cuenta!.consentimientoSenalesEn, isNotNull, reason: 'la fecha la da el servidor');
    });

    test('descargar mis datos: el JSON de GET /cuenta/datos, con sangría y en UTF-8', () async {
      final vm = crear();
      await vm.exportar.ejecutar();
      expect(vm.exportar.resultado!.valorONulo, isA<ExportacionCompartida>());
      expect(exportador.ultimoNombre, 'kaizen-mis-datos.json');
      expect(exportador.ultimoTipo, 'application/json');
      final texto = utf8.decode(exportador.ultimosBytes!);
      expect(texto, contains('\n  "cuenta"'), reason: 'con sangría');
      final json = jsonDecode(texto) as Map<String, dynamic>;
      expect(
        json.keys,
        containsAll(['cuenta', 'habitos', 'registros', 'niveles', 'sugerencias', 'senales', 'capsulas']),
      );
      expect((json['cuenta'] as Map)['email'], 'demo@kaizen.test');
      expect(texto, isNot(contains('KaizenDemo2026')), reason: 'nunca la contraseña');
    });

    test('descargar: si la persona cancela o el archivo no se puede guardar, el resultado lo dice', () async {
      final vm = crear();
      exportador.respuesta = const ExportacionCancelada();
      await vm.exportar.ejecutar();
      expect(vm.exportar.resultado!.valorONulo, isA<ExportacionCancelada>());
      exportador.respuesta = const ExportacionFallida();
      await vm.exportar.ejecutar();
      expect(vm.exportar.resultado!.valorONulo, isA<ExportacionFallida>());
    });

    test('descargar sin red: error y no se entrega ningún archivo', () async {
      final vm = crear(cuenta: _CuentaSinRed());
      await vm.exportar.ejecutar();
      expect(vm.exportar.error!.tipo, TipoError.sinConexion);
      expect(exportador.ultimoNombre, isNull);
    });

    test('eliminar: con la contraseña incorrecta no borra; con la correcta borra todo en el servidor', () async {
      final vm = crear();
      await vm.eliminar.ejecutar('no-es-esta');
      expect(vm.eliminar.error!.tipo, TipoError.credencialesInvalidas);
      expect(datos.usuarios.containsKey('u-demo'), isTrue);

      await vm.eliminar.ejecutar(DatosDemo.contrasenaDemo);
      expect(vm.eliminar.completado, isTrue);
      expect(datos.usuarios.containsKey('u-demo'), isFalse);
      expect(datos.habitos.values.where((h) => h.usuarioId == 'u-demo'), isEmpty);
      expect(datos.senales['u-demo'], isNull);
      expect((await d.auth.entrar(email: 'demo@kaizen.test', contrasena: DatosDemo.contrasenaDemo)).esExito, isFalse);
    });
  });

  group('ServicioSesion (Paso 16)', () {
    late EstadoSesion estado;
    late ServicioSesion servicio;
    var borrados = 0;

    setUp(() async {
      borrados = 0;
      estado = EstadoSesion();
      servicio = ServicioSesion(
        auth: d.auth,
        tokens: d.tokens,
        estado: estado,
        borrarDatosLocales: () async => borrados++,
      );
      await servicio.entrar(email: 'demo@kaizen.test', contrasena: DatosDemo.contrasenaDemo);
    });

    tearDown(() => servicio.cerrar());

    test('nombreCambiado: el riel y el usuario guardado (para abrir sin red) llevan el nombre nuevo', () async {
      await servicio.nombreCambiado('Dani');
      expect(estado.usuario!.nombre, 'Dani');
      expect(estado.usuario!.region, 'MX-NORTE', reason: 'lo demás no cambia');
      expect((await d.tokens.usuarioGuardado())!.nombre, 'Dani');
    });

    test('cuentaEliminada: borra los tokens y la base local y cierra la sesión, sin llamar al servidor', () async {
      final sesionesAntes = datos.renovacionesVigentes.length;
      await servicio.cuentaEliminada();
      expect(estado.iniciada, isFalse);
      expect(await d.tokens.tokenRenovacion(), isNull);
      expect(await d.tokens.usuarioGuardado(), isNull);
      expect(borrados, 1);
      expect(datos.renovacionesVigentes.length, sesionesAntes, reason: 'no manda /auth/salir: la cuenta ya no existe');
    });
  });

  group('ServicioExportarArchivo (Linux)', () {
    late Directory dir;

    setUp(() async => dir = await Directory.systemTemp.createTemp('kaizen_exportar'));
    tearDown(() async => dir.delete(recursive: true));

    test('guarda en la carpeta y no sobrescribe: agrega " (2)"', () async {
      final s = ServicioExportarArchivo(carpeta: () async => dir);
      final bytes = utf8.encode('{"a": 1}');
      final r1 = await s.entregar(nombre: 'kaizen-mis-datos.json', bytes: bytes, tipo: 'application/json');
      final r2 = await s.entregar(nombre: 'kaizen-mis-datos.json', bytes: bytes, tipo: 'application/json');
      expect((r1 as ExportacionGuardada).ruta, endsWith('kaizen-mis-datos.json'));
      expect((r2 as ExportacionGuardada).ruta, endsWith('kaizen-mis-datos (2).json'));
      expect(File(r2.ruta).readAsStringSync(), '{"a": 1}');
    });

    test('sin carpeta de descargas: falla sin tronar', () async {
      final s = ServicioExportarArchivo(carpeta: () async => null);
      expect(
        await s.entregar(nombre: 'x.json', bytes: utf8.encode('{}'), tipo: 'application/json'),
        isA<ExportacionFallida>(),
      );
    });
  });
}
