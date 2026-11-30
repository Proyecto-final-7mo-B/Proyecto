import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Perfil (Paso 16): "Cerrar sesión" está al final de una lista que se construye al bajar.
Future<void> cerrarSesionDesdePerfil(WidgetTester tester) async {
  final boton = find.byKey(const ValueKey('boton-cerrar-sesion'));
  final lista = find.descendant(of: find.byKey(const ValueKey('lista-perfil')), matching: find.byType(Scrollable));
  await tester.scrollUntilVisible(boton, 200, scrollable: lista.first);
  await tester.pumpAndSettle();
  await tester.tap(boton);
  await tester.pumpAndSettle();
}
