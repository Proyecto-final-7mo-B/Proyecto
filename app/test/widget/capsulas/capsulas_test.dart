import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/services/fotos/servicio_fotos.dart';
import 'package:kaizen/domain/models/capsula.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/capsulas/widgets/formulario_capsula.dart';
import 'package:kaizen/ui/capsulas/widgets/lista_capsulas.dart';
import 'package:kaizen/ui/capsulas/widgets/pantalla_capsulas.dart';
import 'package:kaizen/ui/capsulas/widgets/tarjeta_capsula_leida.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';
import 'package:kaizen/ui/core/widgets/boton_volver.dart';

import '../../helpers/app.dart';
import '../../helpers/envolver.dart';

const _escritorio = Size(1440, 900);

/// Una imagen PNG válida de 1 × 1 (la foto de la cápsula en la prueba).
final Uint8List _png1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// La app con cámara y galería simuladas (como en el teléfono).
({Dependencias deps, ServicioFotosEnMemoria fotos}) conFotos() {
  final fotos = ServicioFotosEnMemoria(disponible: true);
  return (
    deps: Dependencias.fake(
      datos: DatosDemo(reloj: () => ahoraPrueba),
      fotos: fotos,
    ),
    fotos: fotos,
  );
}

/// Desplaza la pantalla hasta [f] (en el teléfono, la lista está abajo y no se construye antes).
Future<void> ver(WidgetTester tester, Finder f) async {
  final lista = find.descendant(of: find.byType(PantallaCapsulas), matching: find.byType(Scrollable));
  await tester.scrollUntilVisible(f, 200, scrollable: lista.first);
  await tester.pumpAndSettle();
}

Future<void> tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder fila(String habito) => find.ancestor(of: find.text(habito), matching: find.byType(FilaCapsula));

Finder get campoMensaje => find.byKey(const ValueKey('mensaje-capsula'));

void main() {
  group('Cápsulas', () {
    testWidgets('teléfono: tarjeta del hábito, mensaje, cámara y galería, 7/30/66 y mis cápsulas en orden', (
      tester,
    ) async {
      final p = conFotos();
      await montarApp(tester, ubicacion: Rutas.capsulas, dependencias: p.deps);
      expect(find.byType(PantallaCapsulas), findsOneWidget);
      expect(find.text('Cápsula Kaizen'), findsOneWidget);
      expect(find.text('Un mensaje para tu yo futuro'), findsOneWidget);
      final tarjeta = find.byKey(const ValueKey('tarjeta-habito-capsula'));
      expect(find.descendant(of: tarjeta, matching: find.text('Ejercicio')), findsOneWidget);
      expect(find.descendant(of: tarjeta, matching: find.text('Racha actual: 8 días')), findsOneWidget);
      expect(find.descendant(of: tarjeta, matching: find.text('Se abre en 30 días')), findsOneWidget);
      expect(find.text('¿Para qué hábito?'), findsOneWidget);
      expect(find.text('0 de 500 caracteres'), findsOneWidget);
      expect(find.text('Cámara'), findsOneWidget);
      expect(find.text('Galería'), findsOneWidget);
      expect(find.byKey(const ValueKey('aviso-foto-telefono')), findsNothing);
      for (final d in ['7 días', '30 días', '66 días']) {
        expect(find.text(d), findsWidgets, reason: d);
      }
      expect(find.text('21 días'), findsNothing, reason: 'contrato v1.7');
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('sellar-capsula'))).onPressed, isNull);

      await ver(tester, fila('Ejercicio'));
      final filas = tester.widgetList<FilaCapsula>(find.byType(FilaCapsula)).map((f) => f.capsula.habitoNombre);
      expect(filas, ['Tomar agua', 'Dormir 7 h', 'Ejercicio']);
      expect(find.descendant(of: fila('Tomar agua'), matching: find.text('Lista: 7 días alcanzados')), findsOneWidget);
      expect(find.descendant(of: fila('Tomar agua'), matching: find.text('Abrir')), findsOneWidget);
      expect(find.descendant(of: fila('Dormir 7 h'), matching: find.text('2 de 7 días')), findsOneWidget);
      expect(find.descendant(of: fila('Ejercicio'), matching: find.text('8 de 66 días')), findsOneWidget);
    });

    testWidgets('escritorio: dos columnas y el aviso de que la foto solo se agrega desde el teléfono', (tester) async {
      await montarApp(tester, plataforma: Plataforma.escritorio, tamano: _escritorio, ubicacion: Rutas.capsulas);
      expect(find.text('Nueva cápsula'), findsOneWidget);
      expect(find.text('Mis cápsulas'), findsOneWidget);
      expect(find.text('La foto solo se agrega desde el teléfono, con cámara o galería.'), findsOneWidget);
      expect(find.text('Cámara'), findsNothing);
      expect(find.text('Galería'), findsNothing);
      expect(find.byKey(const ValueKey('tarjeta-habito-capsula')), findsNothing);
      final formulario = tester.getCenter(find.byType(FormularioCapsula));
      final lista = tester.getCenter(find.byType(ListaCapsulas));
      expect(formulario.dx, lessThan(lista.dx), reason: 'el formulario a la izquierda y la lista a la derecha');
    });

    testWidgets('el contador es de caracteres: un emoji cuenta uno y no se puede pasar de 500', (tester) async {
      await montarApp(tester, ubicacion: Rutas.capsulas);
      Finder sellar() => find.byKey(const ValueKey('sellar-capsula'));
      await tester.enterText(campoMensaje, 'Año 😀');
      await tester.pumpAndSettle();
      expect(find.text('5 de 500 caracteres'), findsOneWidget);
      expect(tester.widget<FilledButton>(sellar()).onPressed, isNotNull);
      await tester.enterText(campoMensaje, 'a' * 600);
      await tester.pumpAndSettle();
      expect(find.text('500 de 500 caracteres'), findsOneWidget, reason: 'lo que pasa de 500 se recorta');
      expect(tester.widget<TextField>(campoMensaje).controller!.text, hasLength(500));
      expect(tester.widget<FilledButton>(sellar()).onPressed, isNotNull);
      // Caso extremo: 230 emojis de familia son 230 caracteres pero más de 4096 bytes (lo que acepta la API).
      await tester.enterText(campoMensaje, '👨‍👩‍👧' * 230);
      await tester.pumpAndSettle();
      expect(find.text('El mensaje es demasiado largo (máximo 500 caracteres).'), findsOneWidget);
      expect(tester.widget<FilledButton>(sellar()).onPressed, isNull);
    });

    testWidgets('sellar: avisa, limpia el mensaje y la cápsula aparece en la lista', (tester) async {
      final p = conFotos();
      await montarApp(tester, ubicacion: Rutas.capsulas, dependencias: p.deps);
      await tocar(tester, find.text('Leer').first);
      await tocar(tester, find.text('7 días').first);
      await tester.enterText(campoMensaje, 'Termina el libro.');
      await tocar(tester, find.byKey(const ValueKey('sellar-capsula')));
      expect(find.text('Cápsula sellada. Se abre cuando llegues a 7 días de racha.'), findsOneWidget);
      expect(tester.widget<TextField>(campoMensaje).controller!.text, isEmpty);
      final nueva = p.deps.datosDemo!.capsulas.values.last;
      expect((nueva.mensaje, nueva.rachaObjetivo, nueva.tieneFoto), ('Termina el libro.', 7, false));
      await ver(tester, fila('Leer'));
      expect(find.descendant(of: fila('Leer'), matching: find.text('0 de 7 días')), findsOneWidget);
    });

    testWidgets('abrir la lista: el mensaje en la tarjeta azul y la fila pasa a "Leer"', (tester) async {
      await montarApp(tester, ubicacion: Rutas.capsulas);
      await ver(tester, fila('Tomar agua'));
      await tocar(tester, find.descendant(of: fila('Tomar agua'), matching: find.text('Abrir')));
      expect(find.byType(TarjetaCapsulaLeida), findsOneWidget);
      expect(find.text('Abierta · Tomar agua · racha de 7 días'), findsOneWidget);
      expect(find.textContaining('Si estás leyendo esto, sí pudiste.'), findsOneWidget);
      expect(find.text('Escrita el 3 de noviembre'), findsOneWidget, reason: 'solo la fecha');
      expect(find.textContaining('cifrada'), findsNothing);
      // Ya abierta, pasa al final de la lista.
      await ver(tester, find.byKey(const ValueKey('cerrar-leida')));
      await tocar(tester, find.byKey(const ValueKey('cerrar-leida')));
      await ver(tester, find.descendant(of: fila('Tomar agua'), matching: find.text('Leer')));
      expect(tester.widgetList<FilaCapsula>(find.byType(FilaCapsula)).last.capsula.habitoNombre, 'Tomar agua');
      expect(find.byType(TarjetaCapsulaLeida), findsNothing);
    });

    testWidgets('tocar una sellada antes de tiempo: 409 "Racha 2 de 7"', (tester) async {
      await montarApp(tester, ubicacion: Rutas.capsulas);
      await ver(tester, fila('Dormir 7 h'));
      await tocar(tester, fila('Dormir 7 h'));
      expect(find.text('Racha 2 de 7'), findsOneWidget);
      expect(find.byType(TarjetaCapsulaLeida), findsNothing);
    });

    testWidgets('permiso de cámara: explicación antes; Cancelar no lo pide; Continuar sí y agrega la foto', (
      tester,
    ) async {
      final p = conFotos();
      await montarApp(tester, ubicacion: Rutas.capsulas, dependencias: p.deps);
      await tocar(tester, find.text('Cámara'));
      expect(find.text('¿Usar la cámara?'), findsOneWidget);
      expect(find.textContaining('nunca se sube'), findsOneWidget);
      await tocar(tester, find.text('Cancelar'));
      expect(p.fotos.permisosPedidos, 0);
      await tocar(tester, find.text('Cámara'));
      await tocar(tester, find.text('Continuar'));
      expect(p.fotos.permisosPedidos, 1);
      expect(find.text('Foto agregada.'), findsWidgets, reason: 'el aviso y la nota junto a la miniatura');
      expect(find.byKey(const ValueKey('miniatura-foto')), findsOneWidget);
      expect(find.text('Quitar foto'), findsOneWidget);
      await tocar(tester, find.text('Quitar foto'));
      expect(find.byKey(const ValueKey('miniatura-foto')), findsNothing);
      expect(p.fotos.archivos, isEmpty);
    });

    testWidgets('permiso negado avisa; negado para siempre ofrece "Abrir ajustes"', (tester) async {
      final p = conFotos();
      p.fotos.respuestaAlPedir = PermisoFoto.porPedir;
      await montarApp(tester, ubicacion: Rutas.capsulas, dependencias: p.deps);
      await tocar(tester, find.text('Galería'));
      expect(find.text('¿Abrir tu galería?'), findsOneWidget);
      await tocar(tester, find.text('Continuar'));
      expect(find.textContaining('Sin el permiso no podemos agregar la foto.'), findsOneWidget);

      p.fotos.respuestaAlPedir = PermisoFoto.negadoParaSiempre;
      await tocar(tester, find.text('Galería'));
      await tocar(tester, find.text('Continuar'));
      expect(find.text('El permiso está desactivado'), findsOneWidget);
      await tocar(tester, find.text('Abrir ajustes'));
      expect(p.fotos.ajustesAbiertos, 1);
      await tocar(tester, find.text('Galería'));
      expect(find.text('¿Abrir tu galería?'), findsNothing, reason: 'negado para siempre: directo a los Ajustes');
      expect(find.text('El permiso está desactivado'), findsOneWidget);
      await tocar(tester, find.text('Cancelar'));
      expect(p.fotos.ajustesAbiertos, 1);
    });

    testWidgets('nueva cápsula después de crear el hábito: su nombre bajo el título (no su id) y sin selector', (
      tester,
    ) async {
      final deps = dependenciasPrueba();
      final leer = deps.datosDemo!.habitosDe('u-demo').firstWhere((h) => h.nombre == 'Leer');
      await montarApp(tester, ubicacion: Rutas.nuevaCapsulaDe(leer.id, objetivo: 66), dependencias: deps);
      final encabezado = find.byType(EncabezadoInterno);
      expect(find.descendant(of: encabezado, matching: find.text('Nueva cápsula')), findsOneWidget);
      expect(find.descendant(of: encabezado, matching: find.text('Leer')), findsOneWidget);
      expect(find.text(leer.id), findsNothing);
      expect(find.text('¿Para qué hábito?'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tarjeta-habito-capsula')),
          matching: find.text('Se abre en 66 días'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('cápsula abierta con foto: el mensaje, la foto (con su etiqueta) y la fecha en que se escribió', (
      tester,
    ) async {
      var cerrada = false;
      final capsula = Capsula(
        id: 'c1',
        habitoId: 'h1',
        habitoNombre: 'Leer',
        rachaObjetivo: 30,
        progreso: 30,
        sePuedeAbrir: true,
        estado: EstadoCapsula.abierta,
        tieneFoto: true,
        creadaEn: DateTime(2026, 10, 12, 12),
        abiertaEn: DateTime(2026, 11, 25, 12),
      );
      await montar(
        tester,
        TarjetaCapsulaLeida(
          leida: (
            capsula: capsula,
            mensaje: '¿Ya terminaste el libro?',
            abiertaEn: DateTime(2026, 11, 25, 12),
            foto: _png1x1,
          ),
          onCerrar: () => cerrada = true,
        ),
      );
      expect(find.text('Abierta · Leer · racha de 30 días'), findsOneWidget);
      expect(find.text('¿Ya terminaste el libro?'), findsOneWidget);
      expect(find.byKey(const ValueKey('foto-leida')), findsOneWidget);
      expect(find.bySemanticsLabel('Foto de tu cápsula'), findsOneWidget);
      expect(find.text('Escrita el 12 de octubre'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cerrar-leida')));
      expect(cerrada, isTrue);
    });

    testWidgets('cuenta sin hábitos ni cápsulas', (tester) async {
      await montarApp(tester, ubicacion: Rutas.capsulas, cuentaDemo: 'u-nuevo');
      expect(find.text('Crea un hábito para sellar una cápsula'), findsOneWidget);
      expect(find.text('Aún no tienes cápsulas'), findsOneWidget);
      expect(find.byKey(const ValueKey('sellar-capsula')), findsNothing);
    });
  });
}
