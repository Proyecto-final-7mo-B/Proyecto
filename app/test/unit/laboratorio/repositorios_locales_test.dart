import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/repositories/laboratorio/laboratorio_repository_local.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/data/sync/monitor_conexion.dart';
import 'package:kaizen/domain/models/laboratorio.dart';

/// Copias locales del Paso 13: señales (tabla `senales`) y perspectivas (JSON por semana en `marcas`).
void main() {
  final hoy = DateTime.utc(2026, 11, 25);
  late DatosDemo datos;
  late MonitorConexionManual red;
  late Dependencias d;

  setUp(() {
    datos = DatosDemo(reloj: () => DateTime(2026, 11, 25, 9, 30))..usuarioActual = 'u-demo';
    red = MonitorConexionManual();
    d = Dependencias.fake(datos: datos, monitor: red);
  });
  tearDown(() => d.base.close());

  test('la capa local envuelve a los repositorios del Laboratorio', () {
    expect(d.laboratorio, isA<LaboratorioRepositoryLocal>());
  });

  test(
    'señales: sin red se lee la copia del rango pedido; guardar exige servidor y, si llega, queda en la copia',
    () async {
      final desde = hoy.subtract(const Duration(days: 6));
      expect((await d.senales.listar(desde: desde, hasta: hoy)).valorONulo, hasLength(6));
      expect(await d.almacenLocal.haySenalesGuardadas(), isTrue);

      red.hayRed = false;
      final tres = await d.senales.listar(desde: hoy.subtract(const Duration(days: 3)), hasta: hoy);
      expect(tres.valorONulo!.map((s) => s.fecha.day), [22, 23, 24]);
      final sinRed = await d.senales.guardar(Senal(fecha: hoy, animo: 4, energia: 4));
      expect(sinRed.errorONulo?.tipo, TipoError.sinConexion);
      expect(await d.almacenLocal.senales(desde: hoy, hasta: hoy), isEmpty);

      red.hayRed = true;
      expect((await d.senales.guardar(Senal(fecha: hoy, animo: 4, energia: 2))).esExito, isTrue);
      await d.senales.guardar(Senal(fecha: hoy, animo: 5, energia: 2));
      final copia = await d.almacenLocal.senales(desde: hoy, hasta: hoy);
      expect(copia.single.animo, 5, reason: 'una por día');
    },
  );

  test(
    'perspectivas: copia por semana; sin red, la de esa semana o la más reciente; la más reciente no retrocede',
    () async {
      expect(await d.laboratorio.guardadas(), isNull);
      await d.laboratorio.perspectivas(); // W47
      await d.laboratorio.perspectivas(semana: '2026-W44');
      expect((await d.laboratorio.guardadas())!.semana, '2026-W47');
      expect((await d.laboratorio.guardadas(semana: '2026-W44'))!.datosSuficientes, isFalse);
      expect(await d.laboratorio.guardadas(semana: '2026-W40'), isNull);

      red.hayRed = false;
      expect((await d.laboratorio.perspectivas()).valorONulo!.semana, '2026-W47');
      expect((await d.laboratorio.perspectivas(semana: '2026-W44')).valorONulo!.semana, '2026-W44');
      expect((await d.laboratorio.perspectivas(semana: '2026-W40')).errorONulo?.tipo, TipoError.sinConexion);

      // Ida y vuelta por JSON: los campos de la v1.6 se conservan.
      final rango = (await d.laboratorio.guardadas())!.perspectivas.firstWhere(
        (p) => p.tipo == TipoPerspectiva.rangoEvidencia,
      );
      expect((rango.volumen, rango.optimoDesde, rango.optimoHasta), (210, 150, 300));
    },
  );

  test('cerrar sesión borra las copias', () async {
    await d.laboratorio.perspectivas();
    await d.senales.listar(desde: hoy.subtract(const Duration(days: 6)), hasta: hoy);
    await d.almacenLocal.borrarTodo();
    expect(await d.laboratorio.guardadas(), isNull);
    expect(await d.almacenLocal.haySenalesGuardadas(), isFalse);
  });
}
