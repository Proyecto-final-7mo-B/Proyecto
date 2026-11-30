import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaizen/app.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/config/entorno.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/services/fotos/servicio_fotos.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/capsulas/widgets/lista_capsulas.dart';
import 'package:kaizen/ui/capsulas/widgets/pantalla_capsulas.dart';
import 'package:kaizen/ui/capsulas/widgets/tarjeta_capsula_leida.dart';
import 'package:kaizen/ui/core/widgets/campo_validado.dart';
import 'package:kaizen/ui/hoy/widgets/pantalla_hoy.dart';

/// Flujo del Paso 14 en la app real: entrar → crear "Meditar" con cápsula de 30 días → la pantalla de la cápsula
/// trae el hábito (su nombre, no su id) y los 30 días → foto con la cámara (servicio simulado, tras la explicación)
/// → sellar → aparece en "Mis cápsulas" → abrir "Tomar agua" (lista) muestra su mensaje → "Dormir 7 h" sigue sellada.
/// `flutter test integration_test/capsulas_test.dart -d linux`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Finder campo(String etiqueta) =>
      find.descendant(of: find.widgetWithText(CampoValidado, etiqueta), matching: find.byType(TextField));

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder fila(String habito) => find.ancestor(of: find.text(habito), matching: find.byType(FilaCapsula));

  Future<void> ver(WidgetTester tester, Finder f) async {
    final lista = find.descendant(of: find.byType(PantallaCapsulas), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(f, 200, scrollable: lista.first);
    await tester.pumpAndSettle();
  }

  testWidgets('crear hábito con cápsula, sellar con foto y abrir la que ya llegó', (tester) async {
    final datos = DatosDemo(reloj: () => DateTime(2026, 11, 25, 9, 30));
    final fotos = ServicioFotosEnMemoria(disponible: true);
    await tester.pumpWidget(
      KaizenApp(
        key: UniqueKey(),
        entorno: Entorno.desdeValores(fuente: 'fake', apiBaseUrl: apiProduccion, zonaHorariaDefecto: 'UTC'),
        dependencias: Dependencias.fake(datos: datos, fotos: fotos),
        mostrarHerramientasDev: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Entrar y crear "Meditar" con cápsula de 30 días.
    final campos = find.descendant(of: find.byType(CampoValidado), matching: find.byType(TextField));
    await tester.enterText(campos.at(0), 'demo@kaizen.test');
    await tester.enterText(campos.at(1), DatosDemo.contrasenaDemo);
    await tocar(tester, find.text('Iniciar sesión'));
    for (var i = 0; i < 50 && find.byType(PantallaHoy).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    GoRouter.of(tester.element(find.byType(PantallaHoy))).go(Rutas.nuevoHabitoPersonalizado);
    await tester.pumpAndSettle();
    await tester.enterText(campo('Nombre'), 'Meditar');
    await tocar(tester, find.text('Bienestar'));
    await tocar(tester, find.text('Meditación'));
    await tocar(tester, find.text('30 días'));
    await tocar(tester, find.text('Guardar hábito'));

    // 2. La pantalla de la cápsula: "Nueva cápsula · Meditar" (nunca el id) y 30 días ya elegido.
    final meditar = datos.habitosDe('u-demo').firstWhere((h) => h.nombre == 'Meditar');
    expect(find.byType(PantallaCapsulas), findsOneWidget);
    expect(find.text('Nueva cápsula'), findsWidgets);
    expect(find.text('Meditar'), findsWidgets);
    expect(find.text(meditar.id), findsNothing);

    // 3. Mensaje y foto con la cámara: primero la explicación, luego el permiso.
    await tester.enterText(find.byKey(const ValueKey('mensaje-capsula')), 'Respira. Ya llevas un mes.');
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Cámara'));
    expect(find.text('¿Usar la cámara?'), findsOneWidget);
    await tocar(tester, find.text('Continuar'));
    expect(find.byKey(const ValueKey('miniatura-foto')), findsOneWidget);

    // 4. Sellar: el servidor guarda el mensaje (cifrado en la API real) y solo sabe tiene_foto.
    await tocar(tester, find.byKey(const ValueKey('sellar-capsula')));
    expect(find.text('Cápsula sellada. Se abre cuando llegues a 30 días de racha.'), findsOneWidget);
    final nueva = datos.capsulas.values.firstWhere((c) => c.habitoId == meditar.id);
    expect((nueva.mensaje, nueva.rachaObjetivo, nueva.tieneFoto), ('Respira. Ya llevas un mes.', 30, true));
    expect(fotos.archivos.keys.single, ServicioFotosEnMemoria.rutaDe(nueva.id));
    await ver(tester, fila('Meditar'));
    expect(find.descendant(of: fila('Meditar'), matching: find.text('0 de 30 días')), findsOneWidget);

    // 5. "Dormir 7 h" todavía no: 409 "Racha 2 de 7".
    await ver(tester, fila('Dormir 7 h'));
    await tocar(tester, fila('Dormir 7 h'));
    expect(find.text('Racha 2 de 7'), findsOneWidget);

    // 6. "Tomar agua" ya llegó a 7 días: se abre y se lee.
    await ver(tester, find.descendant(of: fila('Tomar agua'), matching: find.text('Abrir')));
    await tocar(tester, find.descendant(of: fila('Tomar agua'), matching: find.text('Abrir')));
    expect(find.byType(TarjetaCapsulaLeida), findsOneWidget);
    expect(find.textContaining('Si estás leyendo esto, sí pudiste.'), findsOneWidget);
  });
}
