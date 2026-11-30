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
import 'package:kaizen/ui/core/widgets/contador_meta.dart';
import 'package:kaizen/ui/core/widgets/fila_habito.dart';
import 'package:kaizen/ui/core/widgets/indicador_racha.dart';
import 'package:kaizen/ui/habitos/widgets/pantalla_habitos.dart';
import 'package:kaizen/ui/hoy/widgets/pantalla_hoy.dart';

/// Flujo del Paso 13a (contrato v1.9) en la app real: entrar → marcar "Tomar agua" y desmarcarlo (la racha vuelve a
/// la de antes y el día queda pendiente, no "no lo hice") → editar "Leer": meta de 10 a 15 min (el paso de la unidad) y "N por semana" (se
/// abre un nivel nuevo) → eliminar "Leer" (regresa a la lista y ya no está; Hoy deja de contarlo).
/// `flutter test integration_test/ajustes_v1_9_test.dart -d linux`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Finder fila(String nombre) => find.widgetWithText(FilaHabito, nombre);

  /// En ventanas bajas (y en el teléfono, donde lo hecho baja a "Hechos hoy") la fila puede quedar fuera: se regresa
  /// Hoy al inicio y se desplaza hasta ella.
  Future<void> ver(WidgetTester tester, String nombre) async {
    final lista = find.descendant(of: find.byType(PantallaHoy), matching: find.byType(Scrollable)).first;
    tester.state<ScrollableState>(lista).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(fila(nombre), 200, scrollable: lista);
    await tester.pumpAndSettle();
  }

  Future<int> racha(WidgetTester tester, String nombre) async {
    await ver(tester, nombre);
    return tester.widget<IndicadorRacha>(find.descendant(of: fila(nombre), matching: find.byType(IndicadorRacha))).dias;
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('desmarcar = deshacer, editar meta y frecuencia, eliminar', (tester) async {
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
    expect(find.text('2 de 5'), findsOneWidget);
    final hoy = DateTime.utc(2026, 11, 25);
    final leer = datos.habitosDe('u-demo').firstWhere((h) => h.nombre == 'Leer').id;

    // 1. Marcar y desmarcar "Leer": la racha regresa a la de antes y en el "servidor" no queda check-in de hoy.
    final antes = await racha(tester, 'Leer');
    await tocar(tester, find.descendant(of: fila('Leer'), matching: find.byType(BotonCheck)));
    expect(await racha(tester, 'Leer'), antes + 1);
    await tocar(tester, find.descendant(of: fila('Leer'), matching: find.byType(BotonCheck)));
    expect(await racha(tester, 'Leer'), antes);
    final listaHoy = find.descendant(of: find.byType(PantallaHoy), matching: find.byType(Scrollable)).first;
    tester.state<ScrollableState>(listaHoy).position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('2 de 5'), findsOneWidget);
    expect(datos.registros[leer]![hoy], isNull, reason: 'deshacer borra; nunca cumplido: false');

    // 2. Editar "Leer": meta 10 → 15 min (el paso de min) y "N por semana".
    GoRouter.of(tester.element(find.byType(PantallaHoy))).go(Rutas.editarHabito(leer));
    await tester.pumpAndSettle();
    final niveles = datos.niveles[leer]!.length;
    await tocar(tester, find.descendant(of: find.byType(ContadorMeta).first, matching: find.byIcon(Icons.add)));
    expect(find.byKey(const ValueKey('aviso-nivel-nuevo')), findsOneWidget);
    await tocar(tester, find.text('N por sem.'));
    await tocar(tester, find.text('Guardar cambios'));
    expect(datos.habitos[leer]!.meta, 15, reason: 'el paso de min es 5');
    expect(datos.habitos[leer]!.frecuencia.tipo, 'n_por_semana');
    expect(datos.niveles[leer]!.length, niveles + 1);

    // 3. Eliminar "Leer": confirmación, regresa a la lista y ya no está.
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Rutas.editarHabito(leer));
    await tester.pumpAndSettle();
    // El aviso de "Cambios guardados" puede tapar el botón de abajo en ventanas bajas: se quita antes de tocar.
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first).clearSnackBars();
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Eliminar hábito'));
    await tocar(tester, find.widgetWithText(FilledButton, 'Eliminar'));
    expect(find.byType(PantallaHabitos), findsOneWidget);
    expect(datos.habitos[leer], isNull);
    expect(find.text('Leer'), findsNothing);
    await tocar(tester, find.text('Hoy').first);
    expect(find.text('2 de 4'), findsOneWidget);
  });
}
