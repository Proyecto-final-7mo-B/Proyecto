import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaizen/app.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/config/entorno.dart';
import 'package:kaizen/data/services/almacen_seguro.dart';
import 'package:kaizen/data/services/avisos/notificador.dart';
import 'package:kaizen/data/services/base_local/base_local.dart';
import 'package:kaizen/data/services/exportar/servicio_exportar.dart';
import 'package:kaizen/data/services/fotos/servicio_fotos.dart';
import 'package:kaizen/data/sync/monitor_conexion.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/auth/widgets/pantalla_entrar.dart';
import 'package:kaizen/ui/core/widgets/campo_validado.dart';
import 'package:kaizen/ui/core/widgets/estados.dart';

/// Paso 18 · la app real (escritorio) en modo **API** contra el backend levantado en local: entra como Daniela,
/// recorre todas sus pantallas y comprueba que ninguna muestre un error; luego entra como admin y abre el panel y
/// los indicadores. Así se ve si los datos reales (nulos, listas vacías, formas del JSON) truenan alguna pantalla.
///
/// No corre sola: necesita la API (ver `app/docs/modulos/18_api_real.md`).
/// ```bash
/// flutter test integration_test/api_real_test.dart -d linux \
///   --dart-define=KAIZEN_API_URL=http://127.0.0.1:8000/api/v1 --dart-define=KAIZEN_API_CONTRASENA='…'
/// ```
const String _urlDefinida = String.fromEnvironment('KAIZEN_API_URL');
const String _contrasenaDefinida = String.fromEnvironment('KAIZEN_API_CONTRASENA');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final url = _urlDefinida.isNotEmpty ? _urlDefinida : Platform.environment['KAIZEN_API_URL'] ?? '';
  final contrasena = _contrasenaDefinida.isNotEmpty
      ? _contrasenaDefinida
      : Platform.environment['KAIZEN_API_CONTRASENA'] ?? '';

  /// Espera (con tiempo real: hay red de verdad) a que la pantalla deje de cargar.
  Future<void> esperar(WidgetTester tester) async {
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(EstadoCargando).evaluate().isEmpty && i > 5) {
        break;
      }
    }
    await tester.pumpAndSettle();
  }

  Future<void> entrar(WidgetTester tester, String correo) async {
    final campos = find.descendant(of: find.byType(CampoValidado), matching: find.byType(TextField));
    await tester.enterText(campos.at(0), correo);
    await tester.enterText(campos.at(1), contrasena);
    await tester.tap(find.text('Iniciar sesión'));
    for (var i = 0; i < 80 && find.byType(PantallaEntrar).evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await esperar(tester);
  }

  /// Va a [ruta] y devuelve el texto de los errores que se vean (vacío = bien).
  Future<List<String>> visitar(WidgetTester tester, String ruta) async {
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(ruta);
    await esperar(tester);
    return [
      for (final e in tester.widgetList<EstadoError>(find.byType(EstadoError))) '$ruta: ${e.mensaje ?? 'error'}',
      if (find.text('Algo salió mal.').evaluate().isNotEmpty) '$ruta: "Algo salió mal."',
    ];
  }

  Future<Dependencias> montar(WidgetTester tester) async {
    final deps = Dependencias.api(
      Entorno.desdeValores(fuente: 'api', apiBaseUrl: url, zonaHorariaDefecto: 'America/Mexico_City'),
      almacen: AlmacenEnMemoria(),
      base: BaseLocal.enMemoria(),
      monitor: MonitorConexionManual(),
      notificador: NotificadorEnMemoria(),
      fotos: ServicioFotosEnMemoria(),
      exportador: ServicioExportarEnMemoria(),
    );
    await tester.pumpWidget(
      KaizenApp(
        key: UniqueKey(),
        entorno: Entorno.desdeValores(fuente: 'api', apiBaseUrl: url, zonaHorariaDefecto: 'America/Mexico_City'),
        dependencias: deps,
        mostrarHerramientasDev: false,
      ),
    );
    await tester.pumpAndSettle();
    return deps;
  }

  testWidgets('Daniela: todas sus pantallas cargan sin error contra la API real', (tester) async {
    await montar(tester);
    await entrar(tester, 'demo@kaizen.test');
    expect(find.byType(PantallaEntrar), findsNothing, reason: 'entró');
    final errores = <String>[];
    for (final ruta in [
      Rutas.hoy,
      Rutas.habitos,
      Rutas.progreso,
      Rutas.miSemana,
      Rutas.escalera,
      Rutas.laboratorio,
      Rutas.capsulas,
      Rutas.logros,
      Rutas.acerca,
      Rutas.perfil,
      Rutas.privacidad,
      Rutas.nuevoHabito,
    ]) {
      errores.addAll(await visitar(tester, ruta));
    }
    expect(errores, isEmpty, reason: errores.join('\n'));
  }, skip: url.isEmpty);

  testWidgets('admin: el panel carga contra la API real; los indicadores, o la analítica no disponible', (
    tester,
  ) async {
    await montar(tester);
    await entrar(tester, 'admin@kaizen.test');
    final errores = await visitar(tester, Rutas.admin);
    expect(errores, isEmpty, reason: errores.join('\n'));
    final indicadores = await visitar(tester, Rutas.indicadores);
    // Sin el ETL en local, la API responde 503 y la pantalla lo explica (no es una falla de la app).
    expect(
      indicadores.every((e) => e.contains('La analítica no está disponible ahora')),
      isTrue,
      reason: indicadores.join('\n'),
    );
  }, skip: url.isEmpty);
}
