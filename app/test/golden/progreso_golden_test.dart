@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';

import '../helpers/app.dart';

/// Progreso (Paso 15) para compararlo con el bosquejo 05, y "Mi semana" con el móvil 09: Daniela, semana del 23 al 29
/// de noviembre (hoy es miércoles 25).
/// Regenerar (solo si el cambio es intencional): `flutter test --update-goldens --tags golden`.
void main() {
  for (final (nombre, plataforma, tamano, ruta) in [
    ('progreso_movil', Plataforma.movil, const Size(390, 844), Rutas.progreso),
    ('progreso_escritorio', Plataforma.escritorio, const Size(1440, 900), Rutas.progreso),
    ('progreso_web', Plataforma.web, const Size(1440, 900), Rutas.progreso),
    ('mi_semana_movil', Plataforma.movil, const Size(390, 844), Rutas.miSemana),
  ]) {
    testWidgets(nombre, (tester) async {
      await montarApp(tester, plataforma: plataforma, tamano: tamano, ubicacion: ruta);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nombre.png'));
    });
  }

  // El año en barras por mes (revisión de Jael, 29-nov).
  testWidgets('progreso_anio_escritorio', (tester) async {
    await montarApp(
      tester,
      plataforma: Plataforma.escritorio,
      tamano: const Size(1440, 900),
      ubicacion: Rutas.progreso,
    );
    await tester.tap(find.text('Año'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/progreso_anio_escritorio.png'));
  });
}
