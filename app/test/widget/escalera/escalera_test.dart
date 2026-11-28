import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/acerca/widgets/pantalla_acerca.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';
import 'package:kaizen/ui/core/adaptativo/shell_escritorio.dart';
import 'package:kaizen/ui/core/widgets/boton_volver.dart';
import 'package:kaizen/ui/escalera/widgets/pantalla_escalera.dart';
import 'package:kaizen/ui/habitos/widgets/pantalla_formulario_habito.dart';

import '../../helpers/app.dart';

const _escritorio = Size(1440, 900);

Future<void> tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> ver(WidgetTester tester, Finder f) async {
  final lista = find.descendant(of: find.byType(PantallaEscalera), matching: find.byType(Scrollable));
  await tester.scrollUntilVisible(f, 200, scrollable: lista.first);
  await tester.pumpAndSettle();
}

void main() {
  group('Escalera', () {
    testWidgets('teléfono, la de Leer: "nivel 3 de 5", Aquí vas, proyección, banda, motivo e historial', (
      tester,
    ) async {
      final deps = dependenciasPrueba();
      final leer = deps.datosDemo!.habitosDe('u-demo').firstWhere((h) => h.nombre == 'Leer');
      await montarApp(tester, ubicacion: Rutas.escaleraHabito(leer.id), dependencias: deps);
      expect(find.text('Escalera Kaizen'), findsOneWidget);
      expect(find.text('Leer · nivel 3 de 5'), findsWidgets);
      expect(find.text('Aquí vas'), findsOneWidget);
      for (var n = 1; n <= 5; n++) {
        expect(find.byKey(ValueKey('escalon-$n')), findsOneWidget, reason: 'nivel $n');
      }
      expect(find.byKey(const ValueKey('banda-recomendada')), findsOneWidget);
      expect(find.text('Recomendado 30–60'), findsOneWidget);
      expect(find.text('Lo recomendado es 30–60 min: la Escalera te acerca poco a poco.'), findsOneWidget);
      expect(find.textContaining('proyecciones'), findsOneWidget);
      await ver(tester, find.byKey(const ValueKey('micro-paso')));
      expect(find.text('Cumpliste 93 % en 14 días: estás listo para un paso más.'), findsOneWidget);
      expect(find.text('10 → 11 min'), findsOneWidget);
      await ver(tester, find.text('Cómo se decide'));
      expect(find.text('Tú siempre decides.'), findsOneWidget);
      await ver(tester, find.text('Historial de ajustes'));
      await ver(tester, find.textContaining('Hábito creado en nivel 1'));
      expect(find.textContaining('8.5 → 10 min · por tu constancia'), findsOneWidget);
      expect(find.text('Aceptado'), findsNWidgets(2));
      expect(find.textContaining(RegExp(r'\bF\d{2}\b')), findsNothing, reason: 'sin fuentes (regla del 27-nov)');
    });

    testWidgets('Aceptar: sube a nivel 4 con 11 min y el aviso', (tester) async {
      final deps = dependenciasPrueba();
      final leer = deps.datosDemo!.habitosDe('u-demo').firstWhere((h) => h.nombre == 'Leer');
      await montarApp(tester, ubicacion: Rutas.escaleraHabito(leer.id), dependencias: deps);
      await ver(tester, find.text('Aceptar'));
      await tocar(tester, find.text('Aceptar'));
      expect(find.textContaining('Subiste al nivel 4: tu nueva meta es 11 min'), findsOneWidget);
      expect(find.text('Leer · nivel 4 de 6'), findsWidgets);
      expect(find.byKey(const ValueKey('micro-paso')), findsNothing);
    });

    testWidgets('Mantener: la meta no cambia', (tester) async {
      final deps = dependenciasPrueba();
      final leer = deps.datosDemo!.habitosDe('u-demo').firstWhere((h) => h.nombre == 'Leer');
      await montarApp(tester, ubicacion: Rutas.escaleraHabito(leer.id), dependencias: deps);
      await ver(tester, find.text('Mantener'));
      await tocar(tester, find.text('Mantener'));
      expect(find.text('Mantienes tu meta actual.'), findsOneWidget);
      await ver(tester, find.text('Mantenido'));
    });

    testWidgets('escritorio: sección del riel, elegir hábito; ritmo ideal y apagada', (tester) async {
      await montarApp(tester, plataforma: Plataforma.escritorio, tamano: _escritorio);
      await tester.tap(find.descendant(of: find.byType(RielLateral), matching: find.text('Escalera')));
      await tester.pumpAndSettle();
      expect(find.text('Micro-pasos según tu constancia y lo que recomienda la evidencia'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Leer'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Leer')).selected, isTrue);
      expect(find.byKey(const ValueKey('micro-paso')), findsOneWidget);

      await tocar(tester, find.widgetWithText(ChoiceChip, 'Ejercicio'));
      expect(find.byKey(const ValueKey('situacion-ritmoIdeal')), findsOneWidget);
      expect(find.text('Ritmo ideal según la evidencia'), findsOneWidget);
      expect(find.byKey(const ValueKey('explicacion-banda')), findsOneWidget);
      expect(find.textContaining('Estás dentro de lo recomendado'), findsOneWidget);
      expect(find.text('Aquí vas'), findsOneWidget);

      await tocar(tester, find.widgetWithText(ChoiceChip, 'Estudiar inglés'));
      expect(find.byKey(const ValueKey('situacion-apagada')), findsOneWidget);
      await tocar(tester, find.text('Editar hábito'));
      expect(find.byType(PantallaFormularioHabito), findsOneWidget);
    });

    testWidgets('meta excesiva: propone bajar con su motivo', (tester) async {
      await montarApp(
        tester,
        plataforma: Plataforma.escritorio,
        tamano: _escritorio,
        cuentaDemo: 'u-admin',
        ubicacion: Rutas.escalera,
      );
      expect(find.text('Tu meta pasa de lo que recomienda la evidencia: más no siempre es mejor.'), findsOneWidget);
      expect(find.text('300 → 240 min'), findsOneWidget);
      await tocar(tester, find.text('Aceptar'));
      expect(find.textContaining('Ajustaste tu meta a 240 min'), findsOneWidget);
    });

    testWidgets('"¿En qué nos basamos?" abre Acerca de Kaizen', (tester) async {
      await montarApp(tester, plataforma: Plataforma.escritorio, tamano: _escritorio, ubicacion: Rutas.escalera);
      await tocar(tester, find.text('¿En qué nos basamos?'));
      expect(find.byType(PantallaAcerca), findsOneWidget);
    });

    testWidgets('sin hábitos: lo dice con "Nuevo hábito"; si no carga, Reintentar', (tester) async {
      await montarApp(tester, cuentaDemo: 'u-nuevo', ubicacion: Rutas.escalera);
      expect(find.textContaining('Aún no tienes hábitos activos'), findsOneWidget);

      final deps = dependenciasPrueba();
      deps.datosDemo!.fallarSiguiente(const ErrorApp(TipoError.desconocido));
      await montarApp(tester, ubicacion: Rutas.escalera, dependencias: deps);
      expect(find.text('Reintentar'), findsOneWidget);
      await tocar(tester, find.text('Reintentar'));
      expect(find.text('Aquí vas'), findsOneWidget);
    });

    testWidgets('el regreso de la de un hábito va a su detalle', (tester) async {
      final deps = dependenciasPrueba();
      final leer = deps.datosDemo!.habitosDe('u-demo').firstWhere((h) => h.nombre == 'Leer');
      await montarApp(tester, ubicacion: Rutas.habito(leer.id), dependencias: deps);
      await montarApp(tester, ubicacion: Rutas.escaleraHabito(leer.id), dependencias: deps);
      await tocar(tester, find.byType(BotonVolver));
      expect(find.byType(PantallaEscalera), findsNothing);
      expect(find.text('Leer'), findsWidgets, reason: 'el detalle de Leer');
    });
  });
}
