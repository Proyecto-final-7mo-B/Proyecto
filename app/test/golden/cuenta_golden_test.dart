@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';

import '../helpers/app.dart';

/// Cuenta (Paso 16; sin bosquejo, con el sistema de diseño): Perfil de Daniela en el teléfono y en escritorio, y
/// Privacidad en web. Regenerar (solo si el cambio es intencional): `flutter test --update-goldens --tags golden`.
void main() {
  for (final (nombre, plataforma, tamano, ruta) in [
    ('perfil_movil', Plataforma.movil, const Size(390, 844), Rutas.perfil),
    ('perfil_escritorio', Plataforma.escritorio, const Size(1440, 900), Rutas.perfil),
    ('privacidad_web', Plataforma.web, const Size(1440, 900), Rutas.privacidad),
  ]) {
    testWidgets(nombre, (tester) async {
      await montarApp(tester, plataforma: plataforma, tamano: tamano, ubicacion: ruta);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nombre.png'));
    });
  }
}
