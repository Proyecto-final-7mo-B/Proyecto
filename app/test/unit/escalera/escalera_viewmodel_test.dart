import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/repositories/escalera/escalera_repository_fake.dart';
import 'package:kaizen/data/repositories/habitos/habitos_repository_fake.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/domain/models/escalera.dart';
import 'package:kaizen/ui/escalera/view_models/escalera_viewmodel.dart';

/// Miércoles 25-nov-2026, 9:30.
final DateTime _ahora = DateTime(2026, 11, 25, 9, 30);

void main() {
  late DatosDemo datos;

  EscaleraViewModel crear({String? habito}) => EscaleraViewModel(
    habitos: HabitosRepositoryFake(datos),
    escalera: EscaleraRepositoryFake(datos),
    habitoFijo: habito,
    reloj: () => _ahora,
  );

  String idDe(String nombre, [String usuario = 'u-demo']) =>
      datos.habitosDe(usuario).firstWhere((h) => h.nombre == nombre).id;

  setUp(() => datos = DatosDemo(reloj: () => _ahora)..usuarioActual = 'u-demo');

  group('sección del riel', () {
    test('primero el hábito con micro-paso; Leer: 3 alcanzados, "Aquí vas" y 2 proyectados hacia el óptimo', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.habitos.first.nombre, 'Leer');
      expect(vm.tienePendiente(vm.habitos.first.id), isTrue);
      expect(vm.habitos.map((h) => h.activo), everyElement(isTrue));
      expect(vm.habito!.nombre, 'Leer');
      expect(vm.situacion, SituacionEscalera.subiendo);
      expect(
        [for (final e in vm.escalones) (e.nivel, e.meta, e.estado)],
        [
          (1, 7.0, EstadoEscalon.alcanzado),
          (2, 8.5, EstadoEscalon.alcanzado),
          (3, 10.0, EstadoEscalon.actual),
          (4, 11.0, EstadoEscalon.proyectado),
          (5, 16.0, EstadoEscalon.proyectado),
        ],
      );
      expect(vm.totalNiveles, 5, reason: 'como "Nivel 3 de 5" del detalle');
      expect(vm.banda, (desde: 30.0, hasta: 60.0));
      expect(vm.pendiente!.metaPropuesta, 11);
      expect(vm.pendiente!.motivo, MotivoSugerencia.cumplimientoAlto);
      expect([for (final c in vm.historial) c.a], [10.0, 8.5], reason: 'del más reciente al más viejo');
      expect(vm.inicio, isNotNull);
      vm.dispose();
    });

    test('elegir otro hábito: ritmo ideal (sin proyección), apagada; el mismo no recarga', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      await vm.elegir(idDe('Ejercicio'));
      expect(vm.situacion, SituacionEscalera.ritmoIdeal);
      expect(vm.proyectados, isEmpty);
      expect(vm.escalones.last.estado, EstadoEscalon.actual);
      expect(vm.pendiente, isNull);
      await vm.elegir(idDe('Estudiar inglés'));
      expect(vm.situacion, SituacionEscalera.apagada);
      var avisos = 0;
      vm.addListener(() => avisos++);
      await vm.elegir(idDe('Estudiar inglés'));
      await vm.elegir('no-existe');
      expect(avisos, 0);
      vm.dispose();
    });

    test('meta excesiva: propone bajar; sin rango científico: +10 % sin banda', () async {
      datos.usuarioActual = 'u-admin';
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.habito!.nombre, 'Repasar apuntes');
      expect(vm.situacion, SituacionEscalera.excesiva);
      expect(vm.pendiente!.tipo, TipoSugerencia.bajar);
      expect(vm.pendiente!.motivo, MotivoSugerencia.excedeMaximo);
      expect(vm.proyectados, isEmpty, reason: 'no se proyecta subir');
      vm.dispose();

      datos.usuarioActual = 'u-latam';
      final latam = crear();
      await latam.cargar.ejecutar();
      await latam.elegir(idDe('Ahorrar', 'u-latam'));
      expect(latam.situacion, SituacionEscalera.sinReferencia);
      expect(latam.banda, isNull);
      expect(latam.proyectados, [60.0, 70.0]);
      latam.dispose();
    });

    test(
      'aceptar: recarga con el nivel nuevo y el cambio en el historial; responder otra vez no hay pendiente',
      () async {
        final vm = crear();
        await vm.cargar.ejecutar();
        await vm.responder.ejecutar(true);
        final r = vm.responder.resultado!.valorONulo!;
        expect((r.nivel, r.metaNueva), (4, 11.0));
        expect(vm.escalones.where((e) => e.estado == EstadoEscalon.actual).single.meta, 11);
        expect(vm.historial.first.a, 11);
        expect(vm.pendiente, isNull);
        await vm.responder.ejecutar(false);
        expect(vm.responder.error!.tipo, TipoError.noEncontrado);
        vm.dispose();
      },
    );

    test('409 sugerencia-resuelta: recarga y ya no la muestra', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      // Otro dispositivo la respondió.
      await EscaleraRepositoryFake(datos).responder(vm.pendiente!.id, aceptar: false);
      await vm.responder.ejecutar(true);
      expect(vm.responder.error!.tipo, TipoError.sugerenciaResuelta);
      expect(vm.pendiente, isNull);
      vm.dispose();
    });

    test('sin hábitos activos lo dice; si falla, el error', () async {
      datos.usuarioActual = 'u-nuevo';
      final vacio = crear();
      await vacio.cargar.ejecutar();
      expect((vacio.sinHabitos, vacio.cargada), (true, false));
      expect(vacio.escalones, isEmpty);
      expect(vacio.situacion, SituacionEscalera.sinReferencia);
      vacio.dispose();

      datos.usuarioActual = 'u-demo';
      datos.fallarSiguiente(const ErrorApp(TipoError.desconocido));
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.cargar.error!.tipo, TipoError.desconocido);
      vm.dispose();
    });
  });

  group('de un hábito (/habitos/:id/escalera)', () {
    test('carga ese hábito, sin selector', () async {
      final vm = crear(habito: idDe('Leer'));
      await vm.cargar.ejecutar();
      expect(vm.habitos, isEmpty);
      expect(vm.sinHabitos, isFalse);
      expect(vm.habito!.nombre, 'Leer');
      expect(vm.totalNiveles, 5);
      vm.dispose();
    });

    test('un hábito que no existe: el error', () async {
      final vm = crear(habito: 'no-existe');
      await vm.cargar.ejecutar();
      expect(vm.cargar.error!.tipo, TipoError.noEncontrado);
      vm.dispose();
    });

    test('más de 5 niveles: se dibujan los últimos 5', () async {
      final leer = idDe('Leer');
      final vm = crear(habito: leer);
      for (var i = 0; i < 4; i++) {
        final s = Sugerencia(
          id: 's$i',
          habitoId: leer,
          habitoNombre: 'Leer',
          tipo: TipoSugerencia.subir,
          metaActual: datos.habitos[leer]!.meta,
          metaPropuesta: datos.habitos[leer]!.meta + 1,
          cumplimiento14d: 90,
          estado: EstadoSugerencia.pendiente,
          creadaEn: _ahora,
        );
        datos.sugerencias
          ..removeWhere((_, x) => x.habitoId == leer && x.estado == EstadoSugerencia.pendiente)
          ..[s.id] = s;
        await EscaleraRepositoryFake(datos).responder(s.id, aceptar: true);
      }
      await vm.cargar.ejecutar();
      final alcanzados = vm.escalones.where((e) => e.estado != EstadoEscalon.proyectado).toList();
      expect(alcanzados, hasLength(EscaleraViewModel.nivelesVisibles));
      expect(alcanzados.last.estado, EstadoEscalon.actual);
      expect(alcanzados.first.nivel, 3);
      vm.dispose();
    });
  });
}
