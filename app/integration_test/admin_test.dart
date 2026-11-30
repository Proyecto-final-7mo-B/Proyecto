import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaizen/app.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/config/entorno.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/admin/widgets/pantalla_indicadores.dart';
import 'package:kaizen/ui/admin/widgets/pantalla_panel_admin.dart';
import 'package:kaizen/ui/core/widgets/campo_validado.dart';
import 'package:kaizen/ui/hoy/widgets/pantalla_hoy.dart';

/// Flujo del Paso 17 en la app real (escritorio): entrar como admin → el panel → suspender a un usuario con
/// motivo → verlo con el filtro "Suspendidos" → reactivarlo → crear una categoría → los indicadores I1–I8.
/// `flutter test integration_test/admin_test.dart -d linux`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Desplaza la lista hasta [f]: hacia abajo, o hacia arriba con [arriba] (la lista solo construye lo que está cerca
  /// de la vista: en una ventana baja, lo que quedó arriba ya no existe hasta que se regresa).
  Future<void> bajarA(WidgetTester tester, String lista, Finder f, {bool arriba = false}) async {
    final s = find.descendant(of: find.byKey(ValueKey(lista)), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(f, arriba ? -200 : 200, scrollable: s.first);
    await tester.pumpAndSettle();
  }

  Finder campo(String clave) => find.descendant(of: find.byKey(ValueKey(clave)), matching: find.byType(TextField));

  testWidgets('panel: suspender, filtrar, reactivar, crear categoría e indicadores', (tester) async {
    final datos = DatosDemo(reloj: () => DateTime(2026, 11, 25, 9, 30));
    await tester.pumpWidget(
      KaizenApp(
        key: UniqueKey(),
        entorno: Entorno.desdeValores(fuente: 'fake', apiBaseUrl: apiProduccion, zonaHorariaDefecto: 'UTC'),
        dependencias: Dependencias.fake(datos: datos),
        mostrarHerramientasDev: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Entrar como admin y abrir el panel. Se va con el router y no tocando "Admin" en el riel: en una ventana baja
    //    el riel no construye su última sección hasta que se desplaza, y en una angosta solo muestra íconos.
    final campos = find.descendant(of: find.byType(CampoValidado), matching: find.byType(TextField));
    await tester.enterText(campos.at(0), 'admin@kaizen.test');
    await tester.enterText(campos.at(1), DatosDemo.contrasenaDemo);
    await tocar(tester, find.text('Iniciar sesión'));
    for (var i = 0; i < 50 && find.byType(PantallaHoy).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    GoRouter.of(tester.element(find.byType(PantallaHoy))).go(Rutas.admin);
    await tester.pumpAndSettle();
    expect(find.byType(PantallaPanelAdmin), findsOneWidget);
    expect(find.text('542'), findsOneWidget);

    // 2. Suspender a Lucía con motivo.
    await tocar(tester, find.byKey(const ValueKey('accion-u-latam')));
    await tester.enterText(campo('campo-motivo'), 'Publica spam');
    await tocar(tester, find.byKey(const ValueKey('boton-confirmar-suspender')));
    expect(datos.usuarios['u-latam']!.suspendido, isTrue);

    // 3. Filtro "Suspendidos": ella y Sergio. Reactivarla.
    await tocar(tester, find.text('Suspendidos'));
    expect(find.byKey(const ValueKey('usuario-u-latam')), findsOneWidget);
    expect(find.byKey(const ValueKey('usuario-u-suspendido')), findsOneWidget);
    await tocar(tester, find.byKey(const ValueKey('accion-u-latam')));
    await tocar(tester, find.text('Reactivar').last);
    expect(find.byKey(const ValueKey('usuario-u-latam')), findsNothing, reason: 'ya no está suspendida');
    expect(datos.usuarios['u-latam']!.suspendido, isFalse);

    // 4. Crear una categoría.
    await bajarA(tester, 'lista-panel-admin', find.byKey(const ValueKey('boton-nueva-categoria')));
    await tocar(tester, find.byKey(const ValueKey('boton-nueva-categoria')));
    await tester.enterText(campo('campo-nombre-categoria'), 'Música');
    await tocar(tester, find.byKey(const ValueKey('boton-guardar-categoria')));
    expect(datos.categorias.any((c) => c.nombre == 'Música'), isTrue);

    // 5. Los indicadores.
    await bajarA(tester, 'lista-panel-admin', find.byKey(const ValueKey('boton-ver-indicadores')), arriba: true);
    await tocar(tester, find.byKey(const ValueKey('boton-ver-indicadores')));
    expect(find.byType(PantallaIndicadores), findsOneWidget);
    expect(find.byKey(const ValueKey('indicador-I1')), findsOneWidget);
    await bajarA(tester, 'lista-indicadores', find.byKey(const ValueKey('indicador-I8')));
    expect(find.byKey(const ValueKey('indicador-I8')), findsOneWidget);
  });
}
