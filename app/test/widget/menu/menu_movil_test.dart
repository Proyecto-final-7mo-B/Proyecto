import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/acerca/widgets/pantalla_acerca.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';
import 'package:kaizen/ui/core/widgets/boton_volver.dart';
import 'package:kaizen/ui/escalera/widgets/pantalla_escalera.dart';
import 'package:kaizen/ui/hoy/widgets/pantalla_hoy.dart';
import 'package:kaizen/ui/logros/widgets/pantalla_logros.dart';
import 'package:kaizen/ui/notificaciones/widgets/pantalla_notificaciones.dart';

import '../../helpers/app.dart';

final Finder _menu = find.byKey(const ValueKey('menu-lateral'));

Future<void> abrirMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('boton-menu')));
  await tester.pumpAndSettle();
}

Future<void> elegir(WidgetTester tester, String ruta) async {
  await tester.tap(find.byKey(ValueKey('menu-$ruta')));
  await tester.pumpAndSettle();
}

void main() {
  group('Menú lateral del teléfono', () {
    testWidgets('☰ en Hoy abre el menú con las secciones y la cuenta', (tester) async {
      await montarApp(tester);
      expect(_menu, findsNothing);
      await abrirMenu(tester);
      expect(_menu, findsOneWidget);
      for (final texto in [
        'Secciones',
        'Escalera Kaizen',
        'Cápsulas',
        'Logros',
        'Mi semana',
        'Acerca de Kaizen',
        'Tu cuenta',
        'Perfil',
        'Notificaciones',
        'Privacidad',
        'Cerrar sesión',
      ]) {
        expect(
          find.descendant(of: _menu, matching: find.text(texto)),
          findsOneWidget,
          reason: texto,
        );
      }
      expect(find.descendant(of: _menu, matching: find.text('Jael')), findsOneWidget);
      expect(
        find.descendant(of: _menu, matching: find.text('Admin')),
        findsNothing,
        reason: 'no hay admin en el teléfono',
      );
      await tester.tap(find.byTooltip('Cerrar menú'));
      await tester.pumpAndSettle();
      expect(_menu, findsNothing);
    });

    testWidgets('cada opción abre su pantalla; regresar vuelve a donde estaba', (tester) async {
      await montarApp(tester);
      for (final (ruta, tipo) in [
        (Rutas.logros, PantallaLogros),
        (Rutas.escalera, PantallaEscalera),
        (Rutas.acerca, PantallaAcerca),
        (Rutas.notificaciones, PantallaNotificaciones),
      ]) {
        await abrirMenu(tester);
        await elegir(tester, ruta);
        expect(_menu, findsNothing, reason: 'se cierra al elegir');
        expect(find.byType(tipo), findsOneWidget, reason: ruta);
        await tester.tap(find.byType(BotonVolver).first);
        await tester.pumpAndSettle();
        expect(find.byType(PantallaHoy), findsOneWidget, reason: 'regresa a Hoy desde $ruta');
      }
    });

    testWidgets('también está en las demás pantallas principales y marca dónde está el usuario', (tester) async {
      await montarApp(tester, ubicacion: Rutas.habitos);
      await abrirMenu(tester);
      await elegir(tester, Rutas.capsulas);
      expect(find.text('Cápsula Kaizen'), findsWidgets);
      await abrirMenu(tester);
      final capsulas = tester.widget<ListTile>(find.byKey(const ValueKey('menu-${Rutas.capsulas}')));
      expect(capsulas.selected, isTrue);
      final logros = tester.widget<ListTile>(find.byKey(const ValueKey('menu-${Rutas.logros}')));
      expect(logros.selected, isFalse);
    });

    testWidgets('Cerrar sesión desde el menú', (tester) async {
      final sesion = await montarApp(tester, ubicacion: Rutas.progreso);
      await abrirMenu(tester);
      await tester.tap(find.byKey(const ValueKey('menu-salir')));
      await tester.pumpAndSettle();
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(sesion.usuario, isNull);
    });

    testWidgets('escritorio y web no tienen ☰: tienen el riel o la barra superior', (tester) async {
      await montarApp(tester, plataforma: Plataforma.escritorio, tamano: const Size(1440, 900));
      expect(find.byKey(const ValueKey('boton-menu')), findsNothing);
      await montarApp(tester, plataforma: Plataforma.web, tamano: const Size(1440, 900), ubicacion: Rutas.habitos);
      expect(find.byKey(const ValueKey('boton-menu')), findsNothing);
    });
  });
}
