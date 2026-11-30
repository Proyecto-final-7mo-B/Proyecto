import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/adaptativo/menu_movil.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';
import 'package:kaizen/ui/escalera/widgets/pantalla_escalera.dart';
import 'package:kaizen/ui/habitos/widgets/pantalla_detalle_habito.dart';
import 'package:kaizen/ui/laboratorio/widgets/pantalla_laboratorio.dart';
import 'package:kaizen/ui/laboratorio/widgets/tarjeta_perspectiva.dart';
import 'package:kaizen/ui/laboratorio/widgets/tarjeta_senal_dia.dart';

import '../../helpers/app.dart';

const _escritorio = Size(1440, 900);

Future<void> ver(WidgetTester tester, Finder f) async {
  final lista = find.descendant(of: find.byType(PantallaLaboratorio), matching: find.byType(Scrollable));
  await tester.scrollUntilVisible(f, 200, scrollable: lista.first);
  await tester.pumpAndSettle();
}

Future<void> tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> elegirYGuardar(WidgetTester tester, {int animo = 4, int energia = 3}) async {
  await tocar(tester, find.byKey(ValueKey('animo-$animo')));
  await tocar(tester, find.byKey(ValueKey('energia-$energia')));
  await tocar(tester, find.byKey(const ValueKey('guardar-senal')));
}

void main() {
  group('Laboratorio', () {
    testWidgets('teléfono: señal de hoy, cada tipo de perspectiva, tendencia y la leyenda (sin fuentes)', (
      tester,
    ) async {
      await montarApp(tester, ubicacion: Rutas.laboratorio);
      expect(find.byType(PantallaLaboratorio), findsOneWidget);
      expect(find.text('Lo que tus datos dicen sobre ti'), findsOneWidget);
      expect(find.byType(BotonMenu), findsOneWidget, reason: 'Lab es una pestaña de la barra inferior');
      expect(find.text('Señal de hoy'), findsOneWidget);
      expect(find.text('1 = muy bajo · 5 = muy alto'), findsOneWidget);
      expect(find.text('Esta semana notamos'), findsOneWidget);
      expect(find.text('Semana del 16 nov al 22 nov'), findsOneWidget);
      expect(find.byType(TarjetaPerspectiva), findsNWidgets(7));

      for (final (titulo, valor, pie) in [
        ('Ejercicio y energía', '+0.8', '17 días de datos'),
        ('Salud y ánimo', '+0.5', '18 días de datos'),
        ('Tu mejor franja', 'Noche', 'Educación'),
        ('Riesgo de abandono', '40 %', 'Constancia de los últimos 7 días'),
        ('Aeróbico moderado según la evidencia', '210', 'Recomendado: 150–300 · Dentro de lo recomendado'),
        ('Hábito formado', '66 d', '66 días es la mediana científica: a cada quien le toma distinto'),
        ('Cápsula cercana', '5 d', 'Racha objetivo: 7 días'),
      ]) {
        await ver(tester, find.text(titulo));
        final tarjeta = find.ancestor(of: find.text(titulo), matching: find.byType(TarjetaPerspectiva));
        expect(
          find.descendant(of: tarjeta, matching: find.text(valor)),
          findsOneWidget,
          reason: titulo,
        );
        expect(
          find.descendant(of: tarjeta, matching: find.text(pie)),
          findsOneWidget,
          reason: titulo,
        );
      }
      expect(find.text('Llevas 210 min de actividad esta semana; la OMS recomienda 150–300'), findsOneWidget);

      await ver(tester, find.byKey(const ValueKey('tendencia-senales')));
      expect(find.text('Tu ánimo y energía por semana · últimos 30 días'), findsOneWidget);
      expect(find.byKey(const ValueKey('barras-senales')), findsOneWidget, reason: 'barras por semana (29-nov)');
      expect(find.textContaining('29 días con señal'), findsOneWidget);
      await ver(tester, find.byKey(const ValueKey('leyenda-laboratorio')));
      expect(find.text('Muestra asociaciones, no causas. No sustituye orientación médica.'), findsOneWidget);
      expect(find.textContaining(RegExp(r'\bF\d{2}\b')), findsNothing, reason: 'sin fuentes (regla del 27-nov)');
    });

    testWidgets('elegir ánimo y energía y guardar: "Guardada hoy"; cambiarla vuelve a pedir guardar', (tester) async {
      final deps = dependenciasPrueba();
      await montarApp(tester, ubicacion: Rutas.laboratorio, dependencias: deps);
      final guardar = find.byKey(const ValueKey('guardar-senal'));
      expect(tester.widget<FilledButton>(guardar).onPressed, isNull, reason: 'nada elegido');
      await tocar(tester, find.byKey(const ValueKey('animo-4')));
      expect(tester.widget<FilledButton>(guardar).onPressed, isNull, reason: 'falta la energía');
      expect(
        tester.getSemantics(find.byKey(const ValueKey('animo-4'))),
        matchesSemantics(label: 'Ánimo 4 de 5', isButton: true, isSelected: true, hasSelectedState: true),
      );
      await tocar(tester, find.byKey(const ValueKey('energia-3')));
      await tocar(tester, guardar);
      expect(find.text('Tu señal de hoy quedó guardada'), findsOneWidget);
      expect(find.byKey(const ValueKey('senal-guardada')), findsOneWidget);
      expect(guardar, findsNothing);
      expect(deps.datosDemo!.senales['u-demo']![DateTime.utc(2026, 11, 25)]!.animo, 4);

      await tocar(tester, find.byKey(const ValueKey('energia-5')));
      expect(find.byKey(const ValueKey('senal-guardada')), findsNothing);
      expect(tester.widget<FilledButton>(guardar).onPressed, isNotNull);
    });

    testWidgets('sin consentimiento: la señal está apagada; Cancelar no la activa y Activar sí', (tester) async {
      await montarApp(tester, ubicacion: Rutas.laboratorio, cuentaDemo: 'u-nuevo');
      expect(find.byKey(const ValueKey('senal-apagada')), findsOneWidget);
      expect(find.text('Tu señal del día está apagada'), findsOneWidget);
      expect(find.byKey(const ValueKey('tendencia-senales')), findsNothing);
      expect(find.byKey(const ValueKey('datos-insuficientes')), findsOneWidget);
      expect(find.text('Aún no hay suficientes datos'), findsOneWidget);
      await ver(tester, find.byKey(const ValueKey('leyenda-laboratorio')));

      await tocar(tester, find.text('Activar señal del día'));
      expect(find.text('¿Activar tu señal del día?'), findsOneWidget);
      expect(find.textContaining('al retirarlo se borran tus señales'), findsOneWidget);
      await tocar(tester, find.text('Cancelar'));
      expect(find.byKey(const ValueKey('senal-apagada')), findsOneWidget);

      await tocar(tester, find.text('Activar señal del día'));
      await tocar(tester, find.text('Activar'));
      expect(find.text('Señal del día activada'), findsOneWidget);
      expect(find.byKey(const ValueKey('senal-dia')), findsOneWidget);
      await elegirYGuardar(tester);
      expect(find.byKey(const ValueKey('senal-guardada')), findsOneWidget);
    });

    testWidgets('403 consentimiento-requerido al guardar abre el diálogo; al aceptar se guarda', (tester) async {
      final deps = dependenciasPrueba();
      await montarApp(tester, ubicacion: Rutas.laboratorio, dependencias: deps);
      // Se retiró en otro dispositivo después de abrir la pantalla.
      deps.datosDemo!.usuarios['u-demo']!.consentimientoSenales = false;
      await elegirYGuardar(tester, animo: 2, energia: 2);
      expect(find.text('¿Activar tu señal del día?'), findsOneWidget);
      await tocar(tester, find.text('Activar'));
      expect(find.text('Tu señal de hoy quedó guardada'), findsOneWidget);
      expect(deps.datosDemo!.senales['u-demo']![DateTime.utc(2026, 11, 25)]!.energia, 2);
    });

    testWidgets('analítica caída (503) sin copia: error con Reintentar; la señal y la leyenda siguen', (tester) async {
      final deps = dependenciasPrueba();
      deps.datosDemo!.analiticaDisponible = false;
      await montarApp(tester, ubicacion: Rutas.laboratorio, dependencias: deps);
      expect(find.byType(TarjetaSenalDia), findsOneWidget);
      expect(find.text('La analítica no está disponible por ahora.'), findsOneWidget);
      await ver(tester, find.byKey(const ValueKey('leyenda-laboratorio')));
      expect(find.byType(TarjetaPerspectiva), findsNothing);
      deps.datosDemo!.analiticaDisponible = true;
      await tocar(tester, find.text('Reintentar'));
      expect(find.byType(TarjetaPerspectiva), findsWidgets);
    });

    testWidgets('analítica caída (503) con copia: "lo último guardado" y las perspectivas de esa semana', (
      tester,
    ) async {
      final deps = dependenciasPrueba();
      await montarApp(tester, ubicacion: Rutas.laboratorio, dependencias: deps);
      deps.datosDemo!.analiticaDisponible = false;
      await montarApp(tester, ubicacion: Rutas.laboratorio, dependencias: deps);
      expect(find.byKey(const ValueKey('copia-guardada')), findsOneWidget);
      expect(find.text('La analítica no está disponible por ahora. Te mostramos lo último guardado.'), findsOneWidget);
      expect(find.byType(TarjetaPerspectiva), findsWidgets);
      expect(find.text('Semana del 16 nov al 22 nov'), findsOneWidget);
    });

    testWidgets('semanas: ‹ hasta la W44 muestra "datos insuficientes"; › regresa; no hay › en la última', (
      tester,
    ) async {
      await montarApp(tester, ubicacion: Rutas.laboratorio);
      final siguiente = find.byKey(const ValueKey('semana-siguiente'));
      expect(tester.widget<IconButton>(siguiente).onPressed, isNull);
      for (var i = 0; i < 3; i++) {
        await tocar(tester, find.byKey(const ValueKey('semana-anterior')));
      }
      expect(find.text('Semana del 26 oct al 1 nov'), findsOneWidget);
      expect(find.byKey(const ValueKey('datos-insuficientes')), findsOneWidget);
      expect(find.byType(TarjetaPerspectiva), findsNothing);
      await tocar(tester, siguiente);
      expect(find.text('Semana del 2 nov al 8 nov'), findsOneWidget);
      expect(find.byType(TarjetaPerspectiva), findsWidgets);
    });

    testWidgets('escritorio: dos columnas; los hábitos abren su detalle y el riesgo, su escalera', (tester) async {
      await montarApp(tester, plataforma: Plataforma.escritorio, tamano: _escritorio, ubicacion: Rutas.laboratorio);
      final senal = tester.getTopLeft(find.byType(TarjetaSenalDia));
      final primera = tester.getTopLeft(find.byType(TarjetaPerspectiva).first);
      expect(primera.dx, greaterThan(senal.dx + 300), reason: 'las perspectivas van a la derecha');
      final segunda = tester.getTopLeft(find.byType(TarjetaPerspectiva).at(1));
      expect(segunda.dy, primera.dy, reason: 'dos columnas');

      final riesgo = find.ancestor(of: find.text('Riesgo de abandono'), matching: find.byType(TarjetaPerspectiva));
      await tocar(tester, find.descendant(of: riesgo, matching: find.text('Ver escalera')));
      expect(find.byType(PantallaEscalera), findsOneWidget);
      expect(find.textContaining('Estudiar inglés'), findsWidgets);

      await montarApp(tester, plataforma: Plataforma.escritorio, tamano: _escritorio, ubicacion: Rutas.laboratorio);
      final formado = find.ancestor(of: find.text('Hábito formado'), matching: find.byType(TarjetaPerspectiva));
      await tocar(tester, find.descendant(of: formado, matching: find.text('Tomar agua')));
      expect(find.byType(PantallaDetalleHabito), findsOneWidget);
    });
  });
}
