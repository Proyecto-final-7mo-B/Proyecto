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
import 'package:kaizen/ui/laboratorio/widgets/pantalla_laboratorio.dart';
import 'package:kaizen/ui/laboratorio/widgets/tarjeta_perspectiva.dart';

/// Flujo del Paso 13 en la app real: entrar → Laboratorio → elegir ánimo 4 y energía 3 → Guardar → "Guardada hoy" →
/// la semana anterior a la W45 ya no tiene datos suficientes → la analítica se cae y se ve lo último guardado.
/// `flutter test integration_test/laboratorio_test.dart -d linux`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('señal del día, semanas y analítica caída', (tester) async {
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

    // 1. Entrar y abrir el Laboratorio.
    final campos = find.descendant(of: find.byType(CampoValidado), matching: find.byType(TextField));
    await tester.enterText(campos.at(0), 'demo@kaizen.test');
    await tester.enterText(campos.at(1), DatosDemo.contrasenaDemo);
    await tocar(tester, find.text('Iniciar sesión'));
    for (var i = 0; i < 50 && find.byType(PantallaHoy).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final router = GoRouter.of(tester.element(find.byType(PantallaHoy)));
    router.go(Rutas.laboratorio);
    await tester.pumpAndSettle();
    expect(find.byType(PantallaLaboratorio), findsOneWidget);
    expect(find.byType(TarjetaPerspectiva), findsWidgets);

    // 2. Señal de hoy: ánimo 4 y energía 3.
    await tocar(tester, find.byKey(const ValueKey('animo-4')));
    await tocar(tester, find.byKey(const ValueKey('energia-3')));
    await tocar(tester, find.byKey(const ValueKey('guardar-senal')));
    expect(find.byKey(const ValueKey('senal-guardada')), findsOneWidget);
    expect(datos.senales['u-demo']![DateTime.utc(2026, 11, 25)]!.animo, 4);

    // 3. Tres semanas atrás (W44) aún no había 14 días de datos.
    for (var i = 0; i < 3; i++) {
      await tocar(tester, find.byKey(const ValueKey('semana-anterior')));
    }
    expect(find.byKey(const ValueKey('datos-insuficientes')), findsOneWidget);

    // 4. Se cae la analítica: al volver a abrir, lo último guardado.
    datos.analiticaDisponible = false;
    router.go(Rutas.hoy);
    await tester.pumpAndSettle();
    router.go(Rutas.laboratorio);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('copia-guardada')), findsOneWidget);
    expect(find.byType(TarjetaPerspectiva), findsWidgets);
    expect(find.byKey(const ValueKey('senal-guardada')), findsOneWidget, reason: 'la señal de hoy sigue ahí');
  });
}
