@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';

import '../helpers/app.dart';

/// Laboratorio (Paso 13) para compararlo con el bosquejo 07: Daniela, semana 2026-W47, sin señal de hoy.
/// Regenerar (solo si el cambio es intencional): `flutter test --update-goldens --tags golden`.
void main() {
  for (final (nombre, plataforma, tamano) in [
    ('laboratorio_movil', Plataforma.movil, const Size(390, 844)),
    ('laboratorio_escritorio', Plataforma.escritorio, const Size(1440, 900)),
    ('laboratorio_web', Plataforma.web, const Size(1440, 900)),
  ]) {
    testWidgets(nombre, (tester) async {
      await montarApp(tester, plataforma: plataforma, tamano: tamano, ubicacion: Rutas.laboratorio);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nombre.png'));
    });
  }
}
