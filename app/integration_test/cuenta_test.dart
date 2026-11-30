import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaizen/app.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/config/entorno.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/services/exportar/servicio_exportar.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/auth/widgets/pantalla_entrar.dart';
import 'package:kaizen/ui/core/widgets/campo_validado.dart';
import 'package:kaizen/ui/cuenta/widgets/pantalla_perfil.dart';
import 'package:kaizen/ui/cuenta/widgets/pantalla_privacidad.dart';
import 'package:kaizen/ui/hoy/widgets/pantalla_hoy.dart';

/// Flujo del Paso 16 en la app real (derechos ARCO): entrar → Perfil: cambiar el nombre y la contraseña →
/// Privacidad: descargar los datos, retirar el consentimiento de la señal y eliminar la cuenta → la entrada, donde ya
/// no se puede entrar con esa cuenta.
/// `flutter test integration_test/cuenta_test.dart -d linux`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> bajarA(WidgetTester tester, String lista, Finder f) async {
    final s = find.descendant(of: find.byKey(ValueKey(lista)), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(f, 200, scrollable: s.first);
    await tester.pumpAndSettle();
  }

  Finder campo(String clave) => find.descendant(of: find.byKey(ValueKey(clave)), matching: find.byType(TextField));

  Future<void> entrar(WidgetTester tester, String contrasena) async {
    final campos = find.descendant(of: find.byType(CampoValidado), matching: find.byType(TextField));
    await tester.enterText(campos.at(0), 'demo@kaizen.test');
    await tester.enterText(campos.at(1), contrasena);
    await tocar(tester, find.text('Iniciar sesión'));
  }

  testWidgets('perfil, contraseña, descargar mis datos, retirar el consentimiento y eliminar la cuenta', (
    tester,
  ) async {
    final datos = DatosDemo(reloj: () => DateTime(2026, 11, 25, 9, 30));
    final exportador = ServicioExportarEnMemoria();
    const nueva = 'una frase larga y nueva 2026';
    await tester.pumpWidget(
      KaizenApp(
        key: UniqueKey(),
        entorno: Entorno.desdeValores(fuente: 'fake', apiBaseUrl: apiProduccion, zonaHorariaDefecto: 'UTC'),
        dependencias: Dependencias.fake(datos: datos, exportador: exportador),
        mostrarHerramientasDev: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Entrar como Daniela y abrir Perfil.
    await entrar(tester, DatosDemo.contrasenaDemo);
    for (var i = 0; i < 50 && find.byType(PantallaHoy).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    GoRouter.of(tester.element(find.byType(PantallaHoy))).go(Rutas.perfil);
    await tester.pumpAndSettle();
    expect(find.byType(PantallaPerfil), findsOneWidget);

    // 2. Cambiar el nombre.
    await tester.enterText(campo('campo-nombre'), 'Dani');
    await tester.pumpAndSettle();
    await tocar(tester, find.byKey(const ValueKey('boton-guardar-nombre')));
    expect(find.text('Nombre guardado.'), findsOneWidget);
    expect(datos.usuarios['u-demo']!.nombre, 'Dani');

    // 3. Cambiar la contraseña.
    await bajarA(tester, 'lista-perfil', find.byKey(const ValueKey('boton-cambiar-contrasena-perfil')));
    await tocar(tester, find.byKey(const ValueKey('boton-cambiar-contrasena-perfil')));
    await tester.enterText(campo('campo-actual'), DatosDemo.contrasenaDemo);
    await tester.enterText(campo('campo-nueva'), nueva);
    await tester.enterText(campo('campo-confirmar'), nueva);
    await tocar(tester, find.byKey(const ValueKey('boton-cambiar-contrasena')));
    expect(find.text('Contraseña cambiada. Cerramos tus sesiones en otros dispositivos.'), findsOneWidget);

    // 4. Privacidad: descargar mis datos.
    await bajarA(tester, 'lista-perfil', find.byKey(const ValueKey('entrada-privacidad')));
    await tocar(tester, find.byKey(const ValueKey('entrada-privacidad')));
    expect(find.byType(PantallaPrivacidad), findsOneWidget);
    await bajarA(tester, 'lista-privacidad', find.byKey(const ValueKey('boton-descargar-datos')));
    await tocar(tester, find.byKey(const ValueKey('boton-descargar-datos')));
    expect(exportador.ultimoNombre, 'kaizen-mis-datos.json');
    expect(String.fromCharCodes(exportador.ultimosBytes!), contains('"nombre": "Dani"'));

    // 5. Retirar el consentimiento de la señal: se borran las señales.
    final senales = datos.senales['u-demo']!.length;
    await bajarA(tester, 'lista-privacidad', find.byKey(const ValueKey('interruptor-senal')));
    await tocar(tester, find.byKey(const ValueKey('interruptor-senal')));
    await tocar(tester, find.text('Retirar y borrar'));
    expect(find.text('Consentimiento retirado. Se borraron $senales señales.'), findsOneWidget);

    // 6. Eliminar la cuenta: dos confirmaciones, contraseña (la nueva) y la casilla.
    await bajarA(tester, 'lista-privacidad', find.byKey(const ValueKey('boton-eliminar-cuenta')));
    await tocar(tester, find.byKey(const ValueKey('boton-eliminar-cuenta')));
    await tocar(tester, find.text('Continuar'));
    await tester.enterText(campo('campo-contrasena-eliminar'), nueva);
    await tester.pumpAndSettle();
    await tocar(tester, find.byKey(const ValueKey('casilla-entiendo')));
    // El aviso dura 4 s: se busca cuadro por cuadro (en la app real, esperar a que todo se asiente puede tardar más).
    await tester.ensureVisible(find.byKey(const ValueKey('boton-eliminar-definitivo')));
    await tester.tap(find.byKey(const ValueKey('boton-eliminar-definitivo')));
    final aviso = find.text('Tu cuenta se eliminó. Gracias por usar Kaizen.');
    for (var i = 0; i < 40 && aviso.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(aviso, findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(PantallaEntrar), findsOneWidget);

    // 7. Ya no se puede entrar con esa cuenta.
    await entrar(tester, nueva);
    expect(find.byType(PantallaEntrar), findsOneWidget);
    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
  });
}
