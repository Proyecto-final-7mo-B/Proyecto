@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';

import '../helpers/app.dart';

/// Administración (Paso 17) para compararla con los bosquejos 09 y 10: el panel en escritorio y en web, y los
/// indicadores I1–I8 en escritorio (una ventana alta para que se vean los 8).
/// Regenerar (solo si el cambio es intencional): `flutter test --update-goldens --tags golden`.
void main() {
  for (final (nombre, plataforma, tamano, ruta) in [
    ('admin_panel_escritorio', Plataforma.escritorio, const Size(1440, 900), Rutas.admin),
    ('admin_panel_web', Plataforma.web, const Size(1440, 900), Rutas.admin),
    ('admin_indicadores_escritorio', Plataforma.escritorio, const Size(1440, 1500), Rutas.indicadores),
  ]) {
    testWidgets(nombre, (tester) async {
      await montarApp(tester, plataforma: plataforma, tamano: tamano, usuario: adminPrueba, ubicacion: ruta);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nombre.png'));
    });
  }
}
