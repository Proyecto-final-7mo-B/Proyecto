import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaizen/app.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/config/entorno.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/widgets/campo_validado.dart';
import 'package:kaizen/ui/hoy/widgets/pantalla_hoy.dart';
import 'package:kaizen/ui/progreso/widgets/grafica_cumplimiento.dart';
import 'package:kaizen/ui/progreso/widgets/pantalla_mi_semana.dart';
import 'package:kaizen/ui/progreso/widgets/pantalla_progreso.dart';

/// Flujo del Paso 15 en la app real: entrar → Progreso (semana: 7 días, los que no llegan sin dato) → Mes (30) →
/// Año (365) → Mi semana (calificación y mejor racha).
/// `flutter test integration_test/progreso_test.dart -d linux`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('semana, mes, año y Mi semana', (tester) async {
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
    final campos = find.descendant(of: find.byType(CampoValidado), matching: find.byType(TextField));
    await tester.enterText(campos.at(0), 'demo@kaizen.test');
    await tester.enterText(campos.at(1), DatosDemo.contrasenaDemo);
    await tocar(tester, find.text('Iniciar sesión'));
    for (var i = 0; i < 50 && find.byType(PantallaHoy).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    GoRouter.of(tester.element(find.byType(PantallaHoy))).go(Rutas.progreso);
    await tester.pumpAndSettle();
    expect(find.byType(PantallaProgreso), findsOneWidget);

    GraficaCumplimiento grafica() => tester.widget<GraficaCumplimiento>(find.byType(GraficaCumplimiento));
    expect(grafica().dias, hasLength(7));
    expect(grafica().dias.where((d) => d.cumplimiento == null), hasLength(4), reason: 'jueves a domingo');
    await tocar(tester, find.text('Mes'));
    expect(grafica().dias, hasLength(30));
    await tocar(tester, find.text('Año'));
    expect(grafica().dias, hasLength(365));

    GoRouter.of(tester.element(find.byType(PantallaProgreso))).go(Rutas.miSemana);
    await tester.pumpAndSettle();
    expect(find.byType(PantallaMiSemana), findsOneWidget);
    expect(find.text('Mejor racha: Leer, 34'), findsOneWidget);
    expect(find.byKey(const ValueKey('resumen-semana')), findsOneWidget);
  });
}
