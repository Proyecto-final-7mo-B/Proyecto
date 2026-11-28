import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaizen/app.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/config/entorno.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/widgets/campo_validado.dart';
import 'package:kaizen/ui/escalera/widgets/pantalla_escalera.dart';
import 'package:kaizen/ui/hoy/widgets/pantalla_hoy.dart';
import 'package:go_router/go_router.dart';

/// Flujo del Paso 12 en la app real: entrar → Escalera → Leer "nivel 3 de 5" con su micro-paso → Aceptar → nivel 4
/// y el cambio en el historial → Ejercicio: "Ritmo ideal según la evidencia".
/// `flutter test integration_test/escalera_test.dart -d linux`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('micro-paso aceptado y ritmo ideal', (tester) async {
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

    // 1. Entrar y abrir la Escalera.
    final campos = find.descendant(of: find.byType(CampoValidado), matching: find.byType(TextField));
    await tester.enterText(campos.at(0), 'demo@kaizen.test');
    await tester.enterText(campos.at(1), DatosDemo.contrasenaDemo);
    await tocar(tester, find.text('Iniciar sesión'));
    for (var i = 0; i < 50 && find.byType(PantallaHoy).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    GoRouter.of(tester.element(find.byType(PantallaHoy))).go(Rutas.escalera);
    await tester.pumpAndSettle();
    expect(find.byType(PantallaEscalera), findsOneWidget);
    expect(find.text('Leer · nivel 3 de 5'), findsWidgets);
    expect(find.text('Aquí vas'), findsOneWidget);
    expect(find.text('10 → 11 min'), findsOneWidget);

    // 2. Aceptar: nivel 4 con 11 min.
    await tocar(tester, find.text('Aceptar'));
    expect(find.textContaining('Subiste al nivel 4: tu nueva meta es 11 min'), findsOneWidget);
    expect(find.textContaining('10 → 11 min · por tu constancia'), findsOneWidget);

    // 3. Ejercicio ya está en lo recomendado. Para tocar "Aceptar" la lista bajó: en una ventana chica los chips de
    // arriba ya no están construidos, así que primero se regresa hasta verlos.
    final chipEjercicio = find.widgetWithText(ChoiceChip, 'Ejercicio');
    await tester.scrollUntilVisible(
      chipEjercicio,
      -200,
      scrollable: find.descendant(of: find.byType(PantallaEscalera), matching: find.byType(Scrollable)).first,
    );
    await tocar(tester, chipEjercicio);
    expect(find.text('Ritmo ideal según la evidencia'), findsOneWidget);
  });
}
