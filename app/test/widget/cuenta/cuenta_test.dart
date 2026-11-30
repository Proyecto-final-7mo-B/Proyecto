import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/services/exportar/servicio_exportar.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/auth/widgets/pantalla_entrar.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';
import 'package:kaizen/ui/cuenta/widgets/dialogo_contrasena.dart';
import 'package:kaizen/ui/cuenta/widgets/dialogo_eliminar_cuenta.dart';
import 'package:kaizen/ui/cuenta/widgets/pantalla_perfil.dart';
import 'package:kaizen/ui/cuenta/widgets/pantalla_privacidad.dart';
import 'package:kaizen/ui/notificaciones/widgets/pantalla_notificaciones.dart';

import '../../helpers/app.dart';

const Size _escritorio = Size(1280, 900);

/// Baja en Privacidad hasta [f] (la lista es perezosa) y la deja visible.
Future<void> verEnPrivacidad(WidgetTester tester, Finder f) async {
  final lista = find.descendant(of: find.byKey(const ValueKey('lista-privacidad')), matching: find.byType(Scrollable));
  await tester.scrollUntilVisible(f, 200, scrollable: lista.first);
  await tester.pumpAndSettle();
}

Future<void> tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder campo(String clave) => find.descendant(of: find.byKey(ValueKey(clave)), matching: find.byType(TextField));

void main() {
  group('Perfil', () {
    testWidgets('teléfono: resumen de la cuenta, nombre, seguridad, entradas y cerrar sesión', (tester) async {
      await montarApp(tester, ubicacion: Rutas.perfil);
      expect(find.byType(PantallaPerfil), findsOneWidget);
      expect(find.text('Tu cuenta, tu seguridad y tus datos'), findsOneWidget);
      final resumen = find.byKey(const ValueKey('resumen-cuenta'));
      expect(find.descendant(of: resumen, matching: find.text('Daniela Demo')), findsOneWidget);
      expect(find.descendant(of: resumen, matching: find.text('demo@kaizen.test')), findsOneWidget);
      expect(find.descendant(of: resumen, matching: find.text('Región: MX Norte')), findsOneWidget);
      expect(find.descendant(of: resumen, matching: find.textContaining('En Kaizen desde el')), findsOneWidget);
      expect(find.text('Administrador'), findsNothing);
      await tocarEnPerfil(tester, 'entrada-avisos');
      expect(find.byType(PantallaNotificaciones), findsOneWidget, reason: 'Mis avisos, solo en el teléfono');
    });

    testWidgets('guardar el nombre: el botón se habilita al cambiarlo y el riel toma el nombre nuevo', (tester) async {
      final sesion = await montarApp(tester, ubicacion: Rutas.perfil);
      final guardar = find.byKey(const ValueKey('boton-guardar-nombre'));
      expect(tester.widget<FilledButton>(guardar).onPressed, isNull, reason: 'el mismo nombre');
      await tester.enterText(campo('campo-nombre'), '  Dani Contreras ');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(guardar).onPressed, isNotNull);
      await tocar(tester, guardar);
      expect(find.text('Nombre guardado.'), findsOneWidget);
      expect(sesion.usuario!.nombre, 'Dani Contreras');
      expect(tester.widget<TextField>(campo('campo-nombre')).controller!.text, 'Dani Contreras', reason: 'recortado');
      expect(tester.widget<FilledButton>(guardar).onPressed, isNull, reason: 'ya es el nombre guardado');
    });

    testWidgets('un nombre vacío no se puede guardar y dice por qué', (tester) async {
      await montarApp(tester, ubicacion: Rutas.perfil);
      await tester.enterText(campo('campo-nombre'), '');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('boton-guardar-nombre'))).onPressed, isNull);
      expect(find.text('Este campo es obligatorio.'), findsOneWidget);
    });

    testWidgets('cambiar la contraseña: valida, la actual incorrecta sale junto al campo y al final avisa', (
      tester,
    ) async {
      await montarApp(tester, ubicacion: Rutas.perfil);
      await tocarEnPerfil(tester, 'boton-cambiar-contrasena-perfil');
      expect(find.byType(DialogoContrasena), findsOneWidget);
      const nueva = 'una frase larga y nueva 2026';

      await tester.enterText(campo('campo-actual'), 'no-es-esta');
      await tester.enterText(campo('campo-nueva'), nueva);
      await tester.enterText(campo('campo-confirmar'), 'otra cosa distinta');
      await tocar(tester, find.byKey(const ValueKey('boton-cambiar-contrasena')));
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);

      await tester.enterText(campo('campo-confirmar'), nueva);
      await tocar(tester, find.byKey(const ValueKey('boton-cambiar-contrasena')));
      expect(find.text('La contraseña actual no es correcta.'), findsOneWidget);
      expect(find.byType(DialogoContrasena), findsOneWidget, reason: 'sigue abierto');

      await tester.enterText(campo('campo-actual'), DatosDemo.contrasenaDemo);
      await tocar(tester, find.byKey(const ValueKey('boton-cambiar-contrasena')));
      expect(find.byType(DialogoContrasena), findsNothing);
      expect(find.text('Contraseña cambiada. Cerramos tus sesiones en otros dispositivos.'), findsOneWidget);
    });

    testWidgets('escritorio: sin "Mis avisos" (no hay avisos en escritorio); se llega desde el riel', (tester) async {
      await montarApp(tester, plataforma: Plataforma.escritorio, tamano: _escritorio, ubicacion: Rutas.perfil);
      expect(find.byType(PantallaPerfil), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('entrada-acerca')),
        200,
        scrollable: find
            .descendant(of: find.byKey(const ValueKey('lista-perfil')), matching: find.byType(Scrollable))
            .first,
      );
      expect(find.byKey(const ValueKey('entrada-avisos')), findsNothing);
      expect(find.byKey(const ValueKey('entrada-privacidad')), findsOneWidget);
      expect(find.text('En la web tu sesión dura mientras la pestaña esté abierta.'), findsNothing);
    });

    testWidgets('web: avisa que la sesión dura mientras la pestaña esté abierta', (tester) async {
      await montarApp(tester, plataforma: Plataforma.web, tamano: _escritorio, ubicacion: Rutas.perfil);
      await tester.scrollUntilVisible(
        find.text('En la web tu sesión dura mientras la pestaña esté abierta.'),
        200,
        scrollable: find
            .descendant(of: find.byKey(const ValueKey('lista-perfil')), matching: find.byType(Scrollable))
            .first,
      );
      expect(find.text('En la web tu sesión dura mientras la pestaña esté abierta.'), findsOneWidget);
    });

    testWidgets('el admin ve su rol', (tester) async {
      await montarApp(
        tester,
        plataforma: Plataforma.escritorio,
        tamano: _escritorio,
        usuario: adminPrueba,
        ubicacion: Rutas.perfil,
      );
      expect(find.text('Administrador'), findsOneWidget);
    });
  });

  group('Privacidad', () {
    testWidgets('teléfono: aviso de privacidad, los 4 derechos y la señal activa', (tester) async {
      await montarApp(tester, ubicacion: Rutas.perfil);
      await tocarEnPerfil(tester, 'entrada-privacidad');
      expect(find.byType(PantallaPrivacidad), findsOneWidget);
      expect(find.text('Aviso de privacidad'), findsOneWidget);
      expect(find.textContaining('derechos ARCO'), findsWidgets);
      for (final d in ['Acceso', 'Rectificación', 'Cancelación', 'Oposición']) {
        await verEnPrivacidad(tester, find.text(d));
        expect(find.text(d), findsOneWidget);
      }
      await verEnPrivacidad(tester, find.byKey(const ValueKey('interruptor-senal')));
      expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('interruptor-senal'))).value, isTrue);
      expect(find.textContaining('Activa desde el'), findsOneWidget);
    });

    testWidgets('descargar mis datos: entrega el JSON y avisa; en Linux dice dónde se guardó', (tester) async {
      final deps = dependenciasPrueba();
      final exportador = deps.exportador as ServicioExportarEnMemoria;
      await montarApp(tester, ubicacion: Rutas.privacidad, dependencias: deps);
      await tocar(tester, find.byKey(const ValueKey('boton-descargar-datos')));
      expect(exportador.ultimoNombre, 'kaizen-mis-datos.json');
      expect(find.text('Listo: tus datos van en kaizen-mis-datos.json.'), findsOneWidget);

      exportador.respuesta = const ExportacionGuardada('/home/dani/Descargas/kaizen-mis-datos.json');
      await tocar(tester, find.byKey(const ValueKey('boton-descargar-datos')));
      expect(find.text('Tus datos se guardaron en /home/dani/Descargas/kaizen-mis-datos.json'), findsOneWidget);

      exportador.respuesta = const ExportacionFallida();
      await tocar(tester, find.byKey(const ValueKey('boton-descargar-datos')));
      expect(find.text('No se pudo guardar el archivo. Intenta de nuevo.'), findsOneWidget);
    });

    testWidgets('retirar el consentimiento: confirma, borra las señales y lo dice; cancelar no cambia nada', (
      tester,
    ) async {
      final deps = dependenciasPrueba();
      final senales = deps.datosDemo!.senales['u-demo']!.length;
      await montarApp(tester, ubicacion: Rutas.privacidad, dependencias: deps);
      final interruptor = find.byKey(const ValueKey('interruptor-senal'));
      await verEnPrivacidad(tester, interruptor);

      await tocar(tester, interruptor);
      expect(find.text('¿Retirar tu consentimiento?'), findsOneWidget);
      await tocar(tester, find.text('Cancelar'));
      expect(tester.widget<SwitchListTile>(interruptor).value, isTrue);

      await tocar(tester, interruptor);
      await tocar(tester, find.text('Retirar y borrar'));
      expect(find.text('Consentimiento retirado. Se borraron $senales señales.'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(interruptor).value, isFalse);
      expect(find.text('Desactivada'), findsOneWidget);

      await tocar(tester, interruptor);
      expect(find.text('¿Activar tu señal del día?'), findsOneWidget);
      await tocar(tester, find.text('Activar'));
      expect(find.text('Señal del día activada'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(interruptor).value, isTrue);
    });

    testWidgets('eliminar la cuenta: dos confirmaciones, contraseña y casilla; al final, a la entrada', (tester) async {
      final deps = dependenciasPrueba();
      await montarApp(tester, ubicacion: Rutas.privacidad, dependencias: deps);
      final boton = find.byKey(const ValueKey('boton-eliminar-cuenta'));
      await verEnPrivacidad(tester, boton);

      await tocar(tester, boton);
      expect(find.text('¿Eliminar tu cuenta?'), findsOneWidget);
      await tocar(tester, find.text('Cancelar'));
      expect(find.byType(DialogoEliminarCuenta), findsNothing);

      await tocar(tester, boton);
      await tocar(tester, find.text('Continuar'));
      expect(find.byType(DialogoEliminarCuenta), findsOneWidget);
      final definitivo = find.byKey(const ValueKey('boton-eliminar-definitivo'));
      expect(tester.widget<FilledButton>(definitivo).onPressed, isNull, reason: 'sin contraseña ni casilla');
      await tester.enterText(campo('campo-contrasena-eliminar'), 'no-es-esta');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(definitivo).onPressed, isNull, reason: 'falta la casilla');
      await tocar(tester, find.byKey(const ValueKey('casilla-entiendo')));
      await tocar(tester, definitivo);
      expect(find.byType(DialogoEliminarCuenta), findsOneWidget, reason: 'contraseña incorrecta');
      expect(deps.datosDemo!.usuarios.containsKey('u-demo'), isTrue);

      await tester.enterText(campo('campo-contrasena-eliminar'), DatosDemo.contrasenaDemo);
      await tester.pumpAndSettle();
      await tocar(tester, definitivo);
      expect(find.byType(PantallaEntrar), findsOneWidget);
      expect(find.text('Tu cuenta se eliminó. Gracias por usar Kaizen.'), findsOneWidget);
      expect(deps.datosDemo!.usuarios.containsKey('u-demo'), isFalse);
    });

    testWidgets('"Ir a mi perfil" regresa a Perfil', (tester) async {
      await montarApp(tester, ubicacion: Rutas.privacidad);
      await verEnPrivacidad(tester, find.byKey(const ValueKey('boton-ir-perfil')));
      await tocar(tester, find.byKey(const ValueKey('boton-ir-perfil')));
      expect(find.byType(PantallaPerfil), findsOneWidget);
    });
  });
}
