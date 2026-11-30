@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/services/fotos/servicio_fotos.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';

import '../helpers/app.dart';

/// Cápsulas (Paso 14) para compararlas con el bosquejo 08: Daniela escribe una cápsula para "Leer". En el teléfono
/// hay cámara y galería; en escritorio y web, el aviso ámbar y la cápsula "Tomar agua" abierta abajo.
/// Regenerar (solo si el cambio es intencional): `flutter test --update-goldens --tags golden`.
void main() {
  for (final (nombre, plataforma, tamano) in [
    ('capsulas_movil', Plataforma.movil, const Size(390, 844)),
    ('capsulas_escritorio', Plataforma.escritorio, const Size(1440, 900)),
    ('capsulas_web', Plataforma.web, const Size(1440, 900)),
  ]) {
    testWidgets(nombre, (tester) async {
      final movil = plataforma == Plataforma.movil;
      final deps = Dependencias.fake(
        datos: DatosDemo(reloj: () => ahoraPrueba),
        fotos: ServicioFotosEnMemoria(disponible: movil),
      );
      await montarApp(tester, plataforma: plataforma, tamano: tamano, ubicacion: Rutas.capsulas, dependencias: deps);
      await tester.tap(find.text('Leer').first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('mensaje-capsula')),
        'Hoy empiezo porque quiero leer más y distraerme menos…',
      );
      await tester.pumpAndSettle();
      if (!movil) {
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).hideCurrentSnackBar();
        await tester.pumpAndSettle();
      }
      // Sin el cursor parpadeando.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nombre.png'));
    });
  }
}
