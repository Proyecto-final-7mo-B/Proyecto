@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';

import '../helpers/app.dart';

/// Escalera Kaizen (Paso 12) para compararla con el bosquejo 06: la de Leer (nivel 3 de 5, con su micro-paso).
/// Regenerar (solo si el cambio es intencional): `flutter test --update-goldens --tags golden`.
void main() {
  for (final (nombre, plataforma, tamano, bool delHabito) in [
    ('escalera_movil', Plataforma.movil, const Size(390, 844), true),
    ('escalera_escritorio', Plataforma.escritorio, const Size(1440, 900), false),
    ('escalera_web', Plataforma.web, const Size(1440, 900), false),
  ]) {
    testWidgets(nombre, (tester) async {
      final deps = dependenciasPrueba();
      final leer = deps.datosDemo!.habitosDe('u-demo').firstWhere((h) => h.nombre == 'Leer');
      await montarApp(
        tester,
        plataforma: plataforma,
        tamano: tamano,
        ubicacion: delHabito ? Rutas.escaleraHabito(leer.id) : Rutas.escalera,
        dependencias: deps,
      );
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nombre.png'));
    });
  }
}
