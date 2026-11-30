import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/repositories/progreso/progreso_repository.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/data/sync/monitor_conexion.dart';
import 'package:kaizen/domain/models/evidencia.dart';
import 'package:kaizen/domain/models/progreso.dart';
import 'package:kaizen/ui/progreso/view_models/progreso_viewmodel.dart';
import 'package:kaizen/utils/result.dart';

/// Miércoles 25-nov-2026. Daniela: 5 hábitos activos; Leer (Educación) tiene la racha más larga (34).
final DateTime _ahora = DateTime(2026, 11, 25, 9, 30);
final DateTime _hoy = DateTime.utc(2026, 11, 25);

/// Anota qué periodos se pidieron y con qué fecha; puede fallar a propósito.
class _Espia implements ProgresoRepository {
  _Espia(this._real);

  final ProgresoRepository _real;
  final List<(Periodo, DateTime)> pedidos = [];
  ErrorApp? fallar;

  @override
  Future<Result<Progreso>> obtener(Periodo periodo, {required DateTime fecha}) async {
    pedidos.add((periodo, fecha));
    final f = fallar;
    if (f != null) {
      fallar = null;
      return Result.fallo(f);
    }
    return _real.obtener(periodo, fecha: fecha);
  }
}

void main() {
  late DatosDemo datos;
  late MonitorConexionManual red;
  late Dependencias d;
  late _Espia espia;

  ProgresoViewModel crear({String usuario = 'u-demo'}) {
    datos.usuarioActual = usuario;
    return ProgresoViewModel(progreso: espia, habitos: d.habitos, reloj: () => _ahora);
  }

  setUp(() {
    datos = DatosDemo(reloj: () => _ahora);
    red = MonitorConexionManual();
    d = Dependencias.fake(datos: datos, monitor: red);
    espia = _Espia(d.progreso);
  });
  tearDown(() => d.base.close());

  test('al abrir: la semana de hoy (lunes a domingo); los días que no llegan, sin dato', () async {
    final vm = crear();
    await vm.cargar.ejecutar();
    expect(espia.pedidos, [(Periodo.semana, _hoy)]);
    final p = vm.progreso!;
    expect((p.desde, p.hasta, p.habitosActivos), (DateTime.utc(2026, 11, 23), DateTime.utc(2026, 11, 29), 5));
    expect(vm.cumplimientoDiario, hasLength(7));
    expect(vm.cumplimientoDiario.skip(3), everyElement(isNull), reason: 'jueves a domingo todavía no llegan');
    expect(vm.mejorRacha!.categoria, 'Educación');
    expect(vm.habitoConMejorRacha!.nombre, 'Leer');
  });

  test('cambiar de periodo pide mes y año una sola vez y se recuerdan', () async {
    final vm = crear();
    await vm.cargar.ejecutar();
    await vm.elegirPeriodo(Periodo.mes);
    expect(vm.progreso!.periodo, Periodo.mes);
    expect(vm.cumplimientoDiario, hasLength(30));
    await vm.elegirPeriodo(Periodo.anio);
    expect(vm.cumplimientoDiario, hasLength(365));
    final leer = vm.porHabito.firstWhere((h) => h.nombre == 'Leer').cumplimiento!;
    expect(leer, greaterThan(50), reason: 'en el año solo cuentan los días desde que existe el hábito');
    await vm.elegirPeriodo(Periodo.mes);
    await vm.elegirPeriodo(Periodo.semana);
    expect(espia.pedidos.map((x) => x.$1), [Periodo.semana, Periodo.mes, Periodo.anio]);
    expect(espia.pedidos.map((x) => x.$2).toSet(), {_hoy}, reason: 'siempre hasta hoy');
  });

  test('por hábito: el % del periodo y la zona de su meta, por prioridad y después por nombre', () async {
    final vm = crear();
    await vm.cargar.ejecutar();
    final lista = vm.porHabito;
    expect(lista.first.nombre, 'Ejercicio', reason: 'prioridad alta');
    expect(lista.map((h) => h.nombre), containsAll(['Leer', 'Tomar agua', 'Dormir 7 h', 'Estudiar inglés']));
    expect(lista.where((h) => h.zona != null), isNotEmpty);
    expect(lista.firstWhere((h) => h.nombre == 'Leer').zona, ZonaEvidencia.bajo);
  });

  test('calificación de la semana: sólida (≥ 85), buen ritmo (≥ 50), retomar y sin datos', () async {
    final vm = crear();
    await vm.cargar.ejecutar();
    final c = vm.progreso!.cumplimiento!;
    expect(
      vm.calificacion,
      c >= 85
          ? CalificacionSemana.solida
          : c >= 50
          ? CalificacionSemana.buenRitmo
          : CalificacionSemana.retomar,
    );
    final nuevo = crear(usuario: 'u-nuevo');
    await nuevo.cargar.ejecutar();
    expect(nuevo.progreso!.cumplimiento, isNull);
    expect(nuevo.calificacion, CalificacionSemana.sinDatos);
    expect(nuevo.progreso!.variacion, isNull);
    expect(nuevo.progreso!.crecimientoMetas, isNull);
    expect(nuevo.mejorRacha, isNull);
    expect(nuevo.porHabito, isEmpty);
  });

  test('error al abrir: el de cargar; error al cambiar de periodo: se puede reintentar', () async {
    espia.fallar = const ErrorApp(TipoError.errorInterno, status: 500);
    final vm = crear();
    await vm.cargar.ejecutar();
    expect(vm.cargar.error?.tipo, TipoError.errorInterno);
    await vm.cargar.ejecutar();
    expect(vm.progreso, isNotNull);
    espia.fallar = const ErrorApp(TipoError.errorInterno, status: 500);
    await vm.elegirPeriodo(Periodo.mes);
    expect((vm.errorPeriodo?.tipo, vm.progreso), (TipoError.errorInterno, null));
    await vm.reintentarPeriodo();
    expect((vm.errorPeriodo, vm.progreso!.periodo), (null, Periodo.mes));
  });

  test('sin red se ve lo último guardado de ese periodo (copia local)', () async {
    datos.usuarioActual = 'u-demo';
    final conRed = (await d.progreso.obtener(Periodo.semana, fecha: _hoy)).valorONulo!;
    red.hayRed = false;
    final sinRed = (await d.progreso.obtener(Periodo.semana, fecha: _hoy)).valorONulo!;
    expect(sinRed.toJson(), conRed.toJson());
    expect(
      (await d.progreso.obtener(Periodo.anio, fecha: _hoy)).errorONulo?.tipo,
      TipoError.sinConexion,
      reason: 'el año nunca se guardó',
    );
  });
}
