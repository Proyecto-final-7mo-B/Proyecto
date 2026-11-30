import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/domain/models/progreso.dart';
import 'package:kaizen/routing/rutas.dart';
import 'package:kaizen/ui/core/adaptativo/plataforma.dart';
import 'package:kaizen/ui/core/widgets/tarjeta_kpi.dart';
import 'package:kaizen/ui/hoy/widgets/panel_hoy.dart';
import 'package:kaizen/ui/progreso/widgets/grafica_cumplimiento.dart';
import 'package:kaizen/ui/progreso/widgets/pantalla_mi_semana.dart';
import 'package:kaizen/ui/progreso/widgets/pantalla_progreso.dart';
import 'package:kaizen/ui/progreso/widgets/rachas_categoria.dart';
import 'package:kaizen/ui/progreso/widgets/tarjetas_progreso.dart';

import '../../helpers/app.dart';

const _escritorio = Size(1440, 900);

Future<void> ver(WidgetTester tester, Type pantalla, Finder f) async {
  final lista = find.descendant(of: find.byType(pantalla), matching: find.byType(Scrollable));
  await tester.scrollUntilVisible(f, 200, scrollable: lista.first);
  await tester.pumpAndSettle();
}

Future<void> tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  group('Progreso', () {
    testWidgets('teléfono: semana con 2 indicadores, gráfica, rachas, metas, OMS y por hábito; Mi semana', (
      tester,
    ) async {
      await montarApp(tester, ubicacion: Rutas.progreso);
      expect(find.byType(PantallaProgreso), findsOneWidget);
      expect(find.text('Tu constancia en números'), findsOneWidget);
      for (final p in ['Semana', 'Mes', 'Año']) {
        expect(find.text(p), findsOneWidget, reason: p);
      }
      expect(find.byType(TarjetaKpi), findsNWidgets(2));
      expect(find.text('Cumplimiento'), findsOneWidget);
      expect(find.text('Hábitos activos'), findsOneWidget);
      expect(find.text('5'), findsWidgets);
      expect(find.byType(GraficaCumplimiento), findsOneWidget);
      await ver(tester, PantallaProgreso, find.byType(RachasPorCategoria));
      expect(find.text('Mejores rachas'), findsOneWidget);
      expect(find.text('Educación'), findsOneWidget);
      await ver(tester, PantallaProgreso, find.byType(TarjetaPorHabito));
      expect(find.text('Por hábito'), findsOneWidget);
      expect(find.byType(TarjetaMetaOms), findsOneWidget, reason: 'Daniela tiene ejercicio aeróbico');
      final lista = find.descendant(of: find.byType(PantallaProgreso), matching: find.byType(Scrollable)).first;
      tester.state<ScrollableState>(lista).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tocar(tester, find.byKey(const ValueKey('ir-mi-semana')));
      expect(find.byType(PantallaMiSemana), findsOneWidget);
    });

    testWidgets('mes y año: la gráfica cambia de días y no aparece la meta OMS (es semanal)', (tester) async {
      await montarApp(tester, ubicacion: Rutas.progreso);
      await tocar(tester, find.text('Mes'));
      expect(tester.widget<GraficaCumplimiento>(find.byType(GraficaCumplimiento)).dias, hasLength(30));
      await tocar(tester, find.text('Año'));
      expect(tester.widget<GraficaCumplimiento>(find.byType(GraficaCumplimiento)).dias, hasLength(365));
      expect(find.text('Cumplimiento por mes'), findsOneWidget);
      expect(find.byKey(const ValueKey('barras-por-mes')), findsOneWidget, reason: 'barras, no 365 puntos');
      await ver(tester, PantallaProgreso, find.byType(TarjetaPorHabito));
      expect(find.byType(TarjetaMetaOms), findsNothing);
    });

    testWidgets('escritorio: 4 indicadores, gráfica y rachas en columnas', (tester) async {
      await montarApp(tester, plataforma: Plataforma.escritorio, tamano: _escritorio, ubicacion: Rutas.progreso);
      expect(find.byType(TarjetaKpi), findsNWidgets(4));
      expect(find.text('Mejor racha'), findsOneWidget);
      expect(find.text('Crecimiento de metas'), findsOneWidget);
      expect(find.text('Rachas por categoría'), findsOneWidget);
      expect(find.byKey(const ValueKey('ir-mi-semana')), findsNothing, reason: 'Mi semana está en el menú del riel');
      final grafica = tester.getCenter(find.byType(GraficaCumplimiento));
      final rachas = tester.getCenter(find.byType(RachasPorCategoria));
      expect(grafica.dx, lessThan(rachas.dx));
    });

    testWidgets('cuenta sin hábitos: sin datos y sin variación, nada truena', (tester) async {
      await montarApp(tester, ubicacion: Rutas.progreso, cuentaDemo: 'u-nuevo');
      expect(find.text('—'), findsOneWidget, reason: 'cumplimiento sin dato');
      expect(find.text('Aún no hay días con hábitos programados en este periodo.'), findsOneWidget);
      expect(tester.widget<TarjetaKpi>(find.byKey(const ValueKey('kpi-cumplimiento'))).variacion, isNull);
      await ver(tester, PantallaProgreso, find.byType(TarjetaPorHabito));
      expect(find.text('Todavía no hay rachas.'), findsOneWidget);
      expect(find.text('No tienes hábitos activos.'), findsOneWidget);
      expect(find.byType(TarjetaCrecimiento), findsNothing);
      await tocar(tester, find.text('Año'));
      expect(find.byType(GraficaCumplimiento), findsOneWidget);
    });

    testWidgets('Mi semana: calificación, rango de fechas, mejor racha y los hábitos de la semana', (tester) async {
      await montarApp(tester, ubicacion: Rutas.miSemana);
      expect(find.text('Mi semana'), findsWidgets);
      expect(find.text('23 de noviembre al 29 de noviembre'), findsOneWidget);
      expect(find.byKey(const ValueKey('resumen-semana')), findsOneWidget);
      expect(find.textContaining(RegExp('Semana sólida|Vas a buen ritmo|Semana para retomar')), findsOneWidget);
      expect(find.text('Mejor racha: Leer, 34'), findsOneWidget);
      expect(find.byType(GraficaCumplimiento), findsOneWidget);
      await ver(tester, PantallaMiSemana, find.byType(TarjetaPorHabito));
      expect(find.text('Tus hábitos esta semana'), findsOneWidget);
    });
  });

  group('GraficaCumplimiento', () {
    test('año: una barra por mes = cumplidos ÷ programados de los días con dato (29-nov)', () {
      final dias = [
        ProgresoDia(fecha: DateTime.utc(2026, 1, 5), programados: 4, cumplidos: 2, cumplimiento: 50),
        ProgresoDia(fecha: DateTime.utc(2026, 1, 6), programados: 1, cumplidos: 1, cumplimiento: 100),
        ProgresoDia(fecha: DateTime.utc(2026, 3, 1), programados: 0, cumplidos: 0, cumplimiento: null),
        ProgresoDia(fecha: DateTime.utc(2026, 12, 31), programados: 3, cumplidos: 0, cumplimiento: null),
      ];
      final meses = GraficaCumplimiento.porMes(dias);
      expect(meses, hasLength(12));
      expect(meses[0], 60, reason: '3 de 5, no el promedio de 50 y 100');
      expect(meses.sublist(1), everyElement(isNull), reason: 'sin días con dato');
    });

    test('etiquetas del eje: días de la semana, días del mes cada 7 y meses alternos del año', () {
      expect(GraficaCumplimiento.etiquetaDe(Periodo.semana, DateTime.utc(2026, 11, 23), 0), 'L');
      expect(GraficaCumplimiento.etiquetaDe(Periodo.semana, DateTime.utc(2026, 11, 29), 6), 'D');
      expect(GraficaCumplimiento.etiquetaDe(Periodo.mes, DateTime.utc(2026, 11, 8), 7), '8');
      expect(GraficaCumplimiento.etiquetaDe(Periodo.mes, DateTime.utc(2026, 11, 9), 8), isNull);
      expect(GraficaCumplimiento.etiquetaDe(Periodo.anio, DateTime.utc(2026, 1, 1), 0), 'Ene');
      expect(GraficaCumplimiento.etiquetaDe(Periodo.anio, DateTime.utc(2026, 2, 1), 31), isNull);
    });
  });
}
