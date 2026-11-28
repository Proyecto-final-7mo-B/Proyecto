import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/repositories/cuenta/cuenta_repository.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/data/sync/monitor_conexion.dart';
import 'package:kaizen/domain/models/laboratorio.dart';
import 'package:kaizen/domain/models/usuario.dart';
import 'package:kaizen/ui/laboratorio/view_models/laboratorio_viewmodel.dart';
import 'package:kaizen/utils/result.dart';

/// Miércoles 25-nov-2026, 9:30: la última semana completa es la 2026-W47 (16 al 22 de noviembre). Daniela tiene
/// señales del 26-oct al 24-nov; la tendencia es de los 30 días que terminan hoy (27-oct al 25-nov): 29 con señal.
final DateTime _ahora = DateTime(2026, 11, 25, 9, 30);
final DateTime _hoy = DateTime.utc(2026, 11, 25);

/// La cuenta no responde (sin red al abrir): el ViewModel no sabe si hay consentimiento.
class _CuentaSinRed implements CuentaRepository {
  @override
  Future<Result<Cuenta>> obtener() async => const Result.fallo(ErrorApp(TipoError.sinConexion));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late DatosDemo datos;
  late MonitorConexionManual red;
  late Dependencias d;

  LaboratorioViewModel crear({String usuario = 'u-demo', CuentaRepository? cuenta, DateTime? ahora}) {
    datos.usuarioActual = usuario;
    return LaboratorioViewModel(
      senales: d.senales,
      laboratorio: d.laboratorio,
      cuenta: cuenta ?? d.cuenta,
      reloj: () => ahora ?? _ahora,
    );
  }

  setUp(() {
    datos = DatosDemo(reloj: () => _ahora);
    red = MonitorConexionManual();
    d = Dependencias.fake(datos: datos, monitor: red);
  });
  tearDown(() => d.base.close());

  group('señal del día', () {
    test('al abrir: con consentimiento, la tendencia de 30 días, sin señal de hoy y nada elegido', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.cargar.completado, isTrue);
      expect(vm.consiente, isTrue);
      expect(vm.recientes, hasLength(29));
      expect(vm.recientes.first.fecha, DateTime.utc(2026, 10, 27));
      expect(vm.senalDeHoy, isNull);
      expect((vm.animo, vm.energia), (null, null));
      expect(vm.puedeGuardar, isFalse);
      expect(vm.promedioAnimo, inInclusiveRange(2, 5));
      expect(vm.promedioEnergia, inInclusiveRange(2, 5));
    });

    test('elegir ánimo y energía (solo 1–5), guardar, y cambiar la de hoy', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      vm
        ..elegirAnimo(0)
        ..elegirAnimo(6)
        ..elegirAnimo(4);
      expect(vm.animo, 4);
      expect(vm.puedeGuardar, isFalse, reason: 'falta la energía');
      vm.elegirEnergia(3);
      expect(vm.puedeGuardar, isTrue);

      await vm.guardarSenal.ejecutar();
      expect(vm.guardarSenal.completado, isTrue);
      expect(vm.senalDeHoy?.animo, 4);
      expect(vm.guardadaHoy, isTrue);
      expect(vm.puedeGuardar, isFalse);
      expect(vm.recientes, hasLength(30));
      expect(datos.senales['u-demo']![_hoy]!.energia, 3, reason: 'llegó al servidor');

      vm.elegirEnergia(5);
      expect(vm.guardadaHoy, isFalse);
      expect(vm.puedeGuardar, isTrue);
      await vm.guardarSenal.ejecutar();
      expect(vm.recientes, hasLength(30), reason: 'una por día: se reemplaza');
      expect(datos.senales['u-demo']![_hoy]!.energia, 5);

      // Al volver a abrir, la de hoy ya viene elegida.
      final otra = crear();
      await otra.cargar.ejecutar();
      expect((otra.animo, otra.energia), (4, 5));
      expect(otra.guardadaHoy, isTrue);
    });

    test('sin consentimiento: no hay tendencia, guardar lo pide y activarlo guarda la señal elegida', () async {
      final vm = crear(usuario: 'u-nuevo');
      await vm.cargar.ejecutar();
      expect(vm.cargar.completado, isTrue, reason: 'no es un error: la señal es opcional');
      expect(vm.consiente, isFalse);
      expect(vm.recientes, isEmpty);
      vm
        ..elegirAnimo(3)
        ..elegirEnergia(2);
      expect(vm.pideConsentimiento, isTrue);
      expect(vm.puedeGuardar, isFalse);
      vm.consentimientoAtendido();
      expect(vm.pideConsentimiento, isFalse);

      await vm.activarSenales.ejecutar();
      expect(vm.activarSenales.completado, isTrue);
      expect(vm.consiente, isTrue);
      expect(datos.usuarios['u-nuevo']!.consentimientoSenales, isTrue);
      expect(vm.guardadaHoy, isTrue, reason: 'se guardó la que ya estaba elegida');
      expect(datos.senales['u-nuevo']![_hoy]!.animo, 3);
    });

    test('403 consentimiento-requerido (la cuenta no respondió al abrir): se pide el consentimiento', () async {
      datos.usuarios['u-demo']!.consentimientoSenales = false;
      final vm = crear(cuenta: _CuentaSinRed());
      await vm.cargar.ejecutar();
      expect(vm.consiente, isNull);
      vm
        ..elegirAnimo(5)
        ..elegirEnergia(5);
      expect(vm.puedeGuardar, isTrue, reason: 'no se sabe: se intenta');
      await vm.guardarSenal.ejecutar();
      expect(vm.guardarSenal.error?.tipo, TipoError.consentimientoRequerido);
      expect(vm.consiente, isFalse);
      expect(vm.pideConsentimiento, isTrue);
    });

    test(
      'sin red y sin copia: la carga falla; con copia, se ven las señales guardadas y guardar no se puede',
      () async {
        red.hayRed = false;
        final vm = crear();
        await vm.cargar.ejecutar();
        expect(vm.cargar.error?.tipo, TipoError.sinConexion);

        red.hayRed = true;
        await vm.cargar.ejecutar();
        expect(vm.recientes, hasLength(29));

        red.hayRed = false;
        final offline = crear();
        await offline.cargar.ejecutar();
        expect(offline.cargar.completado, isTrue);
        expect(offline.recientes, hasLength(29), reason: 'la copia local');
        offline
          ..elegirAnimo(2)
          ..elegirEnergia(2);
        await offline.guardarSenal.ejecutar();
        expect(offline.guardarSenal.error?.tipo, TipoError.sinConexion);
        expect(offline.senalDeHoy, isNull, reason: 'no se guarda sin el servidor');
      },
    );
  });

  group('perspectivas', () {
    test('la última semana completa: suficientes, los 7 tipos de la demo y la fecha del cálculo', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.ultimaCompleta, '2026-W47');
      expect(vm.semana, '2026-W47');
      expect(vm.rangoSemana, (desde: DateTime.utc(2026, 11, 16), hasta: DateTime.utc(2026, 11, 22)));
      final p = vm.perspectivas!;
      expect(p.datosSuficientes, isTrue);
      expect(p.perspectivas.map((x) => x.tipo).toSet(), {
        TipoPerspectiva.asociacion,
        TipoPerspectiva.franjaHoraria,
        TipoPerspectiva.riesgoAbandono,
        TipoPerspectiva.rangoEvidencia,
        TipoPerspectiva.habitoFormado,
        TipoPerspectiva.capsulaCercana,
      });
      expect(p.generadoEn, DateTime.utc(2026, 11, 23, 15, 3));
      expect(vm.desdeCopia, isFalse);
      expect(vm.puedeIrAdelante, isFalse);
      expect(vm.puedeIrAtras, isTrue);
    });

    test('semanas atrás: con 14 días de señales alcanza (W45); con 7 no (W44); y hasta 12 semanas', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      await vm.semanaAnterior();
      await vm.semanaAnterior();
      expect(vm.semana, '2026-W45');
      expect(vm.perspectivas!.datosSuficientes, isTrue, reason: '26-oct al 8-nov: 14 días');
      await vm.semanaAnterior();
      expect(vm.semana, '2026-W44');
      expect(vm.perspectivas!.datosSuficientes, isFalse, reason: '26-oct al 1-nov: 7 días');
      expect(vm.perspectivas!.perspectivas, isEmpty);
      await vm.semanaSiguiente();
      expect(vm.semana, '2026-W45');

      while (vm.puedeIrAtras) {
        await vm.semanaAnterior();
      }
      expect(vm.semana, '2026-W36', reason: '12 semanas antes del 25-nov');
      await vm.semanaAnterior();
      expect(vm.semana, '2026-W36');
    });

    test('analítica caída (503) sin copia: error solo en las perspectivas; con copia: lo último guardado', () async {
      datos.analiticaDisponible = false;
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.cargar.completado, isTrue, reason: 'la señal sigue funcionando');
      expect(vm.errorPerspectivas?.tipo, TipoError.analiticaNoDisponible);
      expect(vm.perspectivas, isNull);

      datos.analiticaDisponible = true;
      await vm.reintentarPerspectivas();
      expect(vm.errorPerspectivas, isNull);
      expect(vm.perspectivas!.perspectivas, isNotEmpty);

      datos.analiticaDisponible = false;
      final otra = crear();
      await otra.cargar.ejecutar();
      expect(otra.errorPerspectivas, isNull);
      expect(otra.desdeCopia, isTrue);
      expect(otra.perspectivas!.semana, '2026-W47');
      expect(otra.perspectivas!.perspectivas, hasLength(vm.perspectivas!.perspectivas.length));

      // Otra semana sin copia: el error.
      await otra.semanaAnterior();
      expect(otra.errorPerspectivas?.tipo, TipoError.analiticaNoDisponible);
      expect(otra.desdeCopia, isFalse);
    });

    test('503 en una semana nueva que aún no tiene copia: se muestra la más reciente guardada', () async {
      final vm = crear();
      await vm.cargar.ejecutar(); // Guarda la W47.
      await vm.semanaAnterior(); // Y la W46 (no cambia cuál es la más reciente).
      datos.analiticaDisponible = false;
      // Una semana después, la última completa es la W48 y no hay copia de ella.
      final despues = crear(ahora: DateTime(2026, 12, 2, 9, 30));
      await despues.cargar.ejecutar();
      expect(despues.ultimaCompleta, '2026-W48');
      expect(despues.desdeCopia, isTrue);
      expect(despues.semana, '2026-W47', reason: 'la semana que se muestra es la de la copia');
      expect(despues.puedeIrAdelante, isTrue);
    });

    test('Lucía solo ve las perspectivas de sus hábitos (Leer y Tomar agua)', () async {
      final vm = crear(usuario: 'u-latam');
      await vm.cargar.ejecutar();
      expect(vm.perspectivas!.perspectivas.map((p) => p.habitos.single.nombre), ['Leer', 'Tomar agua']);
    });
  });
}
