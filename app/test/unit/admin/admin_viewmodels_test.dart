import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/repositories/admin/admin_repository_fake.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/domain/models/analitica.dart';
import 'package:kaizen/ui/admin/view_models/indicadores_viewmodel.dart';
import 'package:kaizen/ui/admin/view_models/panel_admin_viewmodel.dart';

final DateTime _ahora = DateTime(2026, 11, 25, 9, 30);

void main() {
  late DatosDemo datos;
  late Dependencias d;

  setUp(() {
    datos = DatosDemo(reloj: () => _ahora)..usuarioActual = 'u-admin';
    d = Dependencias.fake(datos: datos);
  });

  PanelAdminViewModel crear() => PanelAdminViewModel(admin: d.admin);

  group('PanelAdminViewModel', () {
    test('carga: indicadores clave, por región (de mayor a menor), clúster, catálogo y la primera página', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.cargar.completado, isTrue);
      expect(vm.usuariosActivos, 542);
      expect(vm.variacion, -3.5);
      expect(vm.cumplimientoGlobal, 47.0);
      expect(vm.categoriasActivas, 5);
      expect([for (final r in vm.porRegion) r.region], ['MX-CENTRO-SUR', 'MX-NORTE', 'LATAM']);
      expect(vm.cluster!.enLinea, 3);
      expect(vm.categorias, hasLength(5));
      expect(vm.usuarios!.total, 50);
      expect(vm.usuarios!.elementos, hasLength(8));
      expect(vm.haySiguiente, isTrue);
      expect(vm.hayAnterior, isFalse);
    });

    test('sin analítica: las cifras quedan en null y no hay regiones, pero el panel carga', () async {
      datos.analiticaDisponible = false;
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.cargar.completado, isTrue);
      expect(vm.analitica, isNull);
      expect(vm.usuariosActivos, isNull);
      expect(vm.cumplimientoGlobal, isNull);
      expect(vm.porRegion, isEmpty);
      expect(vm.usuarios!.total, 50);
    });

    test('sin clúster (503): la tarjeta se oculta; lo demás sigue', () async {
      datos.clusterDisponible = false;
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.cargar.completado, isTrue);
      expect(vm.cluster, isNull);
      expect(vm.usuariosActivos, 542);
    });

    test('un usuario normal recibe 403 al cargar', () async {
      datos.usuarioActual = 'u-demo';
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.cargar.error!.tipo, TipoError.rolInsuficiente);
    });

    test('filtros: región, estado, correo exacto (no parcial) y paginación', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      await vm.elegirRegion('LATAM');
      expect(vm.usuarios!.total, 16);
      expect(vm.usuarios!.elementos.every((u) => u.region == 'LATAM'), isTrue);
      await vm.elegirRegion(null);
      await vm.elegirEstado(EstadoUsuarios.suspendidos);
      expect(vm.usuarios!.total, 1);
      expect(vm.usuarios!.elementos.single.emailMascara, 's***@kaizen.test');
      await vm.elegirEstado(EstadoUsuarios.todos);

      await vm.buscarCorreo('  Demo@Kaizen.test ');
      expect(vm.usuarios!.total, 1, reason: 'se normaliza: sin espacios y en minúsculas');
      await vm.buscarCorreo('demo@');
      expect(vm.usuarios!.total, 0, reason: 'la búsqueda es solo exacta');
      await vm.buscarCorreo('');
      expect(vm.usuarios!.total, 50);

      await vm.paginaSiguiente();
      expect(vm.pagina, 2);
      expect(vm.hayAnterior, isTrue);
      await vm.paginaAnterior();
      expect(vm.pagina, 1);
      // Cambiar un filtro regresa a la primera página.
      await vm.paginaSiguiente();
      await vm.elegirEstado(EstadoUsuarios.activos);
      expect(vm.pagina, 1);
      expect(vm.usuarios!.total, 49);
    });

    test(
      'suspender: el motivo es obligatorio (422); un admin no se suspende (403); al suspender, la fila cambia',
      () async {
        final vm = crear();
        await vm.cargar.ejecutar();
        await vm.suspender.ejecutar((id: 'u-latam', motivo: 'no'));
        expect(vm.suspender.error!.tipo, TipoError.validacion);
        await vm.suspender.ejecutar((id: 'u-admin', motivo: 'Prueba de admin'));
        expect(PanelAdminViewModel.esRolInsuficiente(vm.suspender.error), isTrue);

        await vm.suspender.ejecutar((id: 'u-latam', motivo: '  Publica spam  '));
        expect(vm.suspender.completado, isTrue);
        final fila = vm.usuarios!.elementos.firstWhere((u) => u.id == 'u-latam');
        expect(fila.suspendido, isTrue);
        expect(fila.suspensionMotivo, 'Publica spam');
        expect(datos.usuarios['u-latam']!.suspendido, isTrue);
      },
    );

    test('con el filtro "Activos", suspender saca a la persona de la tabla; reactivar la regresa', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      await vm.elegirEstado(EstadoUsuarios.activos);
      expect(vm.usuarios!.total, 49);
      await vm.suspender.ejecutar((id: 'u-latam', motivo: 'Publica spam'));
      expect(vm.usuarios!.total, 48);
      await vm.elegirEstado(EstadoUsuarios.suspendidos);
      expect(vm.usuarios!.total, 2);
      await vm.reactivar.ejecutar('u-latam');
      expect(vm.usuarios!.total, 1);
      expect(datos.usuarios['u-latam']!.suspendido, isFalse);
    });

    test('catálogo: crear (y el 409 si se repite), renombrar, desactivar y una subcategoría', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      await vm.crearCategoria.ejecutar('  Música ');
      expect(vm.categorias.map((c) => c.nombre), contains('Música'));
      await vm.crearCategoria.ejecutar('música');
      expect(vm.crearCategoria.error!.tipo, TipoError.nombreDuplicado);

      final musica = vm.categorias.firstWhere((c) => c.nombre == 'Música');
      await vm.actualizarCategoria.ejecutar((id: musica.id, nombre: 'Música y arte', activa: false));
      final editada = vm.categorias.firstWhere((c) => c.id == musica.id);
      expect(editada.nombre, 'Música y arte');
      expect(editada.activa, isFalse);
      expect(vm.categoriasActivas, 5, reason: 'del resumen de métricas al cargar');

      final pasos = vm.categorias.expand((c) => c.subcategorias).firstWhere((s) => s.clave == 'pasos');
      await vm.actualizarSubcategoria.ejecutar((id: pasos.id, activa: false));
      expect(vm.categorias.expand((c) => c.subcategorias).firstWhere((s) => s.id == pasos.id).activa, isFalse);
    });
  });

  group('IndicadoresViewModel', () {
    test('los 8 indicadores en orden, con su gráfica', () async {
      final vm = IndicadoresViewModel(admin: d.admin);
      await vm.cargar.ejecutar();
      expect([for (final i in vm.indicadores) i.codigo], ['I1', 'I2', 'I3', 'I4', 'I5', 'I6', 'I7', 'I8']);
      expect(vm.analitica!.datosSinteticos, isTrue);
      expect(vm.analitica!.etl!.version, '0.3.0');
      expect(vm.indicadores[4].nota, isNotNull, reason: 'I5 explica por qué falta Finanzas');
    });

    test('sin analítica: 503 analitica-no-disponible y nada que mostrar', () async {
      datos.analiticaDisponible = false;
      final vm = IndicadoresViewModel(admin: d.admin);
      await vm.cargar.ejecutar();
      expect(vm.cargar.error!.tipo, TipoError.analiticaNoDisponible);
      expect(vm.analitica, isNull);
      expect(vm.indicadores, isEmpty);
    });
  });

  group('gráficas de Matplotlib (v1.11)', () {
    test('el fake: la PNG del recurso; 404 con un código que no existe; 503 sin analítica; 403 a un usuario', () async {
      final leidas = <String>[];
      final repo = AdminRepositoryFake(
        datos,
        cargarRecurso: (ruta) async {
          leidas.add(ruta);
          return Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
        },
      );
      expect((await repo.grafica('I5')).valorONulo, [0x89, 0x50, 0x4E, 0x47]);
      expect(leidas, ['assets/graficas_demo/I5.png']);
      expect((await repo.grafica('I9')).errorONulo!.tipo, TipoError.noEncontrado);
      datos.analiticaDisponible = false;
      expect((await repo.grafica('I1')).errorONulo!.tipo, TipoError.analiticaNoDisponible);
      datos
        ..analiticaDisponible = true
        ..usuarioActual = 'u-demo';
      expect((await repo.grafica('I1')).errorONulo!.tipo, TipoError.rolInsuficiente);
    });

    test(
      'la vista empieza en la app; cada PNG se pide una vez; si falla, se vuelve a pedir; recargar la olvida',
      () async {
        var pedidas = 0;
        var falla = true;
        final repo = AdminRepositoryFake(
          datos,
          cargarRecurso: (ruta) async {
            pedidas++;
            if (falla) {
              throw StateError('sin recurso');
            }
            return Uint8List.fromList([1]);
          },
        );
        final vm = IndicadoresViewModel(admin: repo);
        await vm.cargar.ejecutar();
        expect(vm.vista, VistaGraficas.app);
        var avisos = 0;
        vm.addListener(() => avisos++);
        vm
          ..elegirVista(VistaGraficas.matplotlib)
          ..elegirVista(VistaGraficas.matplotlib);
        expect(vm.vista, VistaGraficas.matplotlib);
        expect(avisos, 1, reason: 'elegir la misma vista no avisa');

        expect((await vm.imagen('I1')).esExito, isFalse);
        falla = false;
        expect((await vm.imagen('I1')).esExito, isTrue, reason: 'tras un error se vuelve a pedir');
        await vm.imagen('I1');
        expect(pedidas, 2, reason: 'la que sí llegó se guarda');
        await vm.cargar.ejecutar();
        await vm.imagen('I1');
        expect(pedidas, 3, reason: 'otra corrida del ETL: se vuelve a pedir');
      },
    );
  });

  group('lectura tolerante de la analítica', () {
    test('un I1 con días sin dato y una serie vacía no truenan', () {
      final i = IndicadorAnalitica.fromJson({
        'codigo': 'I1',
        'titulo': 'Cumplimiento diario',
        'grafica': 'lineas',
        'series': [
          {'etiqueta': '2026-11-24', 'valor': null, 'semanal': 50.0},
        ],
      });
      expect(IndicadorAnalitica.valor(i.series.single, 'valor'), isNull);
      expect(IndicadorAnalitica.fromJson(const {}).series, isEmpty);
    });
  });
}
