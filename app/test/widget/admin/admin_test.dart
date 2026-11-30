import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/admin/widgets/dialogos_admin.dart';
import 'package:kaizen/ui/admin/widgets/pantalla_indicadores.dart';
import 'package:kaizen/ui/admin/widgets/pantalla_panel_admin.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';

import '../../helpers/app.dart';

const Size _escritorio = Size(1440, 900);

Future<Dependencias> montarPanel(WidgetTester tester, {String ruta = Rutas.admin, Dependencias? deps}) async {
  final d = deps ?? dependenciasPrueba();
  await montarApp(
    tester,
    plataforma: Plataforma.escritorio,
    tamano: _escritorio,
    usuario: adminPrueba,
    ubicacion: ruta,
    dependencias: d,
  );
  return d;
}

Future<void> ver(WidgetTester tester, Finder f, {String lista = 'lista-panel-admin'}) async {
  final s = find.descendant(of: find.byKey(ValueKey(lista)), matching: find.byType(Scrollable));
  await tester.scrollUntilVisible(f, 200, scrollable: s.first);
  await tester.pumpAndSettle();
}

Future<void> tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _en(String clave, Finder f) => find.descendant(of: find.byKey(ValueKey(clave)), matching: f);

void main() {
  group('Panel de administración', () {
    testWidgets('indicadores clave, usuarios enmascarados, regiones, clúster y catálogo (bosquejo 09)', (tester) async {
      await montarPanel(tester);
      expect(find.byType(PantallaPanelAdmin), findsOneWidget);
      expect(_en('kpi-usuarios', find.text('542')), findsOneWidget);
      expect(_en('kpi-usuarios', find.text('−3.5 %')), findsOneWidget);
      expect(_en('kpi-cumplimiento', find.text('47 %')), findsOneWidget);
      expect(_en('kpi-nodos', find.text('3 de 3')), findsOneWidget);
      expect(_en('kpi-categorias', find.text('5')), findsOneWidget);
      expect(find.text('Correos enmascarados'), findsOneWidget);
      expect(find.textContaining('@kaizen.test'), findsNWidgets(8), reason: '8 por página');
      expect(find.text('demo@kaizen.test'), findsNothing, reason: 'nunca el correo completo');
      expect(find.text('1–8 de 50'), findsOneWidget);
      expect(_en('tarjeta-regiones', find.textContaining('MX Centro-Sur')), findsOneWidget);
      await ver(tester, find.byKey(const ValueKey('tarjeta-catalogo')));
      expect(_en('tarjeta-cluster', find.text('primario')), findsOneWidget);
      expect(_en('tarjeta-cluster', find.text('réplica síncrona')), findsOneWidget);
      expect(_en('tarjeta-cluster', find.text('Al día')), findsNWidgets(2));
      for (final c in ['Ejercicio', 'Salud', 'Bienestar', 'Educación', 'Finanzas']) {
        expect(find.byKey(ValueKey('categoria-$c')), findsOneWidget);
      }
    });

    testWidgets('sin analítica: el aviso y "—"; sin clúster: ni su tarjeta ni "Nodos en línea"', (tester) async {
      final d = dependenciasPrueba();
      d.datosDemo!
        ..analiticaDisponible = false
        ..clusterDisponible = false;
      await montarPanel(tester, deps: d);
      expect(find.textContaining('La analítica del HomeLab no respondió'), findsOneWidget);
      expect(_en('kpi-usuarios', find.text('—')), findsOneWidget);
      expect(_en('kpi-cumplimiento', find.text('—')), findsOneWidget);
      expect(find.byKey(const ValueKey('kpi-nodos')), findsNothing);
      expect(find.text('Sin datos de la analítica.'), findsOneWidget);
      await ver(tester, find.byKey(const ValueKey('tarjeta-catalogo')));
      expect(find.byKey(const ValueKey('tarjeta-cluster')), findsNothing);
    });

    testWidgets('suspender: el motivo es obligatorio; luego la fila dice Suspendido y ofrece Reactivar', (
      tester,
    ) async {
      final d = await montarPanel(tester);
      await tocar(tester, find.byKey(const ValueKey('accion-u-latam')));
      expect(find.byType(DialogoSuspender), findsOneWidget);
      expect(find.text('Suspender a l***@kaizen.test'), findsOneWidget);
      await tocar(tester, find.byKey(const ValueKey('boton-confirmar-suspender')));
      expect(find.text('Este campo es obligatorio.'), findsOneWidget);
      await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey('campo-motivo')), matching: find.byType(TextField)),
        'Publica spam',
      );
      await tocar(tester, find.byKey(const ValueKey('boton-confirmar-suspender')));
      expect(find.byType(DialogoSuspender), findsNothing);
      expect(find.text('l***@kaizen.test quedó suspendido.'), findsOneWidget);
      expect(_en('usuario-u-latam', find.text('Suspendido')), findsOneWidget);
      expect(_en('usuario-u-latam', find.text('Reactivar')), findsOneWidget);
      expect(d.datosDemo!.usuarios['u-latam']!.suspensionMotivo, 'Publica spam');
    });

    testWidgets('reactivar con confirmación; el admin no tiene acción', (tester) async {
      final d = await montarPanel(tester);
      expect(_en('usuario-u-admin', find.text('—')), findsOneWidget);
      await tocar(tester, find.byKey(const ValueKey('accion-u-suspendido')));
      expect(find.text('¿Reactivar a s***@kaizen.test?'), findsOneWidget);
      await tocar(tester, find.text('Reactivar').last);
      expect(find.text('s***@kaizen.test se reactivó.'), findsOneWidget);
      expect(_en('usuario-u-suspendido', find.text('Activo')), findsOneWidget);
      expect(d.datosDemo!.usuarios['u-suspendido']!.suspendido, isFalse);
    });

    testWidgets('filtros: suspendidos, búsqueda exacta por correo y paginación', (tester) async {
      await montarPanel(tester);
      await tocar(tester, find.text('Suspendidos'));
      expect(find.textContaining('@kaizen.test'), findsOneWidget);
      expect(find.text('1–1 de 1'), findsOneWidget);
      await tocar(tester, find.text('Todos'));

      await tester.enterText(find.byKey(const ValueKey('campo-buscar-correo')), 'latam@kaizen.test');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('usuario-u-latam')), findsOneWidget);
      expect(find.text('1–1 de 1'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('campo-buscar-correo')), 'latam@');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('No hay usuarios con ese filtro.'), findsOneWidget, reason: 'solo exacta');
      await tocar(tester, find.byTooltip('Limpiar'));
      expect(find.text('1–8 de 50'), findsOneWidget);

      await tocar(tester, find.byKey(const ValueKey('pagina-siguiente')));
      expect(find.text('9–16 de 50'), findsOneWidget);
      await tocar(tester, find.byKey(const ValueKey('pagina-anterior')));
      expect(find.text('1–8 de 50'), findsOneWidget);
    });

    testWidgets('catálogo: crear (y el nombre repetido), desactivar una subcategoría y una categoría', (tester) async {
      final d = await montarPanel(tester);
      await ver(tester, find.byKey(const ValueKey('boton-nueva-categoria')));
      await tocar(tester, find.byKey(const ValueKey('boton-nueva-categoria')));
      final nombre = find.descendant(
        of: find.byKey(const ValueKey('campo-nombre-categoria')),
        matching: find.byType(TextField),
      );
      await tester.enterText(nombre, 'Salud');
      await tocar(tester, find.byKey(const ValueKey('boton-guardar-categoria')));
      expect(find.text('Ya existe una categoría con ese nombre.'), findsOneWidget);
      await tester.enterText(nombre, 'Música');
      await tocar(tester, find.byKey(const ValueKey('boton-guardar-categoria')));
      expect(find.text('Categoría «Música» creada.'), findsOneWidget);
      await ver(tester, find.byKey(const ValueKey('categoria-Música')));
      expect(find.byKey(const ValueKey('categoria-Música')), findsOneWidget);

      await tocar(tester, find.byKey(const ValueKey('categoria-Ejercicio')));
      expect(find.text('Editar «Ejercicio»'), findsOneWidget);
      await tocar(tester, find.byKey(const ValueKey('interruptor-sub-pasos')));
      expect(
        d.datosDemo!.categorias.expand((c) => c.subcategorias).firstWhere((s) => s.clave == 'pasos').activa,
        isFalse,
      );
      await tocar(tester, find.byKey(const ValueKey('interruptor-categoria')));
      await tocar(tester, find.byKey(const ValueKey('boton-guardar-categoria')));
      expect(find.text('Cambios guardados.'), findsOneWidget);
      await ver(tester, find.byKey(const ValueKey('tarjeta-catalogo')));
      expect(find.text('Ejercicio (inactiva)'), findsOneWidget);
    });

    testWidgets('un usuario normal no llega al panel', (tester) async {
      await montarApp(tester, plataforma: Plataforma.escritorio, tamano: _escritorio, ubicacion: Rutas.admin);
      expect(find.byType(PantallaPanelAdmin), findsNothing);
    });
  });

  group('Indicadores', () {
    testWidgets('desde el panel: los 8 indicadores, datos sintéticos, la nota de I5 y "asociación, no causa"', (
      tester,
    ) async {
      await montarPanel(tester);
      await tocar(tester, find.byKey(const ValueKey('boton-ver-indicadores')));
      expect(find.byType(PantallaIndicadores), findsOneWidget);
      expect(find.text('Datos agregados y seudonimizados'), findsOneWidget);
      expect(find.byKey(const ValueKey('pildora-sinteticos')), findsOneWidget);
      expect(find.textContaining('ETL 0.3.0'), findsOneWidget);
      for (final c in ['I1', 'I2', 'I3', 'I4', 'I5', 'I6', 'I7', 'I8']) {
        await ver(tester, find.byKey(ValueKey('indicador-$c')), lista: 'lista-indicadores');
        expect(find.byKey(ValueKey('indicador-$c')), findsOneWidget, reason: c);
      }
      await ver(tester, find.byKey(const ValueKey('indicador-I5')), lista: 'lista-indicadores');
      expect(find.textContaining('Finanzas no aparece'), findsOneWidget);
      expect(find.text('Asociación, no causa.'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Usuarios activos por región: MX Centro-Sur: 351.4')), findsOneWidget);
    });

    testWidgets('sin analítica: lo explica y deja reintentar', (tester) async {
      final d = dependenciasPrueba();
      d.datosDemo!.analiticaDisponible = false;
      await montarPanel(tester, ruta: Rutas.indicadores, deps: d);
      expect(find.textContaining('La analítica no está disponible ahora'), findsOneWidget);
      d.datosDemo!.analiticaDisponible = true;
      await tocar(tester, find.text('Reintentar'));
      expect(find.byKey(const ValueKey('indicador-I1')), findsOneWidget);
    });
  });

  group('Gráficas de Matplotlib (v1.11)', () {
    Future<void> esperarImagenes(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
    }

    testWidgets('el selector cambia a las PNG del servidor; tocar una la amplía; regresar a la app', (tester) async {
      await montarPanel(tester, ruta: Rutas.indicadores);
      expect(find.byKey(const ValueKey('indicador-I1')), findsOneWidget, reason: 'empieza con las de la app');
      expect(find.byKey(const ValueKey('matplotlib-I1')), findsNothing);

      await tocar(tester, find.text('Matplotlib (servidor)'));
      await esperarImagenes(tester);
      expect(find.byKey(const ValueKey('indicador-I1')), findsNothing);
      final tarjeta = find.byKey(const ValueKey('matplotlib-I1'));
      expect(tarjeta, findsOneWidget);
      expect(find.descendant(of: tarjeta, matching: find.byType(Image)), findsOneWidget);
      expect(find.textContaining('las mismas clases del reporte técnico'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Cumplimiento diario: gráfica de Matplotlib dibujada en el servidor')),
        findsOneWidget,
      );
      for (final c in ['I2', 'I3', 'I4', 'I5', 'I6', 'I7', 'I8']) {
        await ver(tester, find.byKey(ValueKey('matplotlib-$c')), lista: 'lista-indicadores');
        await esperarImagenes(tester);
        expect(
          find.descendant(of: find.byKey(ValueKey('matplotlib-$c')), matching: find.byType(Image)),
          findsOneWidget,
        );
      }

      await tester.tap(
        find.descendant(of: find.byKey(const ValueKey('matplotlib-I8')), matching: find.byType(InkWell)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ampliada-I8')), findsOneWidget);
      expect(find.descendant(of: find.byType(Dialog), matching: find.byType(InteractiveViewer)), findsOneWidget);
      await tocar(tester, find.byTooltip('Cerrar'));
      expect(find.byKey(const ValueKey('ampliada-I8')), findsNothing);

      final s = find.descendant(of: find.byKey(const ValueKey('lista-indicadores')), matching: find.byType(Scrollable));
      await tester.scrollUntilVisible(find.text('Gráficas de la app'), -300, scrollable: s.first);
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Gráficas de la app'));
      await tester.scrollUntilVisible(find.byKey(const ValueKey('indicador-I1')), -300, scrollable: s.first);
      expect(find.byKey(const ValueKey('indicador-I1')), findsOneWidget);
    });

    testWidgets('si la analítica se cae después de cargar, cada tarjeta lo dice', (tester) async {
      final d = await montarPanel(tester, ruta: Rutas.indicadores);
      d.datosDemo!.analiticaDisponible = false;
      await tocar(tester, find.text('Matplotlib (servidor)'));
      await esperarImagenes(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('matplotlib-I1')),
          matching: find.textContaining('La analítica no está disponible ahora'),
        ),
        findsOneWidget,
      );
    });
  });
}
