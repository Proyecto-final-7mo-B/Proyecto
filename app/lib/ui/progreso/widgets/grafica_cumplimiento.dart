import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../domain/models/progreso.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/fechas.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/tarjeta_kaizen.dart';

/// "Cumplimiento diario" (bosquejos 05 y 09): una línea de 0 a 100 % con un punto por día del periodo. Los días que
/// todavía no llegan (o sin nada programado) vienen en `null` y no se dibujan: la línea se corta.
///
/// En el **año**, 365 puntos se leían mal (revisión de Jael, 29-nov): se dibuja **una barra por mes** con el
/// cumplimiento del mes (check-ins cumplidos entre programados de los días que ya pasaron). Los meses sin datos quedan
/// vacíos.
class GraficaCumplimiento extends StatelessWidget {
  const GraficaCumplimiento({required this.dias, required this.periodo, this.alto = 180, super.key});

  final List<ProgresoDia> dias;
  final Periodo periodo;
  final double alto;

  static const Color colorLinea = KaizenColores.azul600;

  /// Etiqueta del eje X para el día [i] del periodo (o `null` si no lleva).
  static String? etiquetaDe(Periodo periodo, DateTime fecha, int i) => switch (periodo) {
    Periodo.semana => const ['L', 'Ma', 'Mi', 'J', 'V', 'S', 'D'][fecha.weekday - 1],
    Periodo.mes => fecha.day == 1 || fecha.day % 7 == 1 ? '${fecha.day}' : null,
    Periodo.anio => fecha.day == 1 && fecha.month.isOdd ? Fechas.nombreMes(fecha.month).substring(0, 3) : null,
  };

  /// Cumplimiento de cada mes (enero a diciembre) a partir de los días: Σ cumplidos ÷ Σ programados de los días con
  /// dato; `null` si el mes no tiene ninguno.
  static List<double?> porMes(List<ProgresoDia> dias) {
    final programados = List<int>.filled(12, 0);
    final cumplidos = List<int>.filled(12, 0);
    for (final d in dias) {
      if (d.cumplimiento == null) {
        continue;
      }
      programados[d.fecha.month - 1] += d.programados;
      cumplidos[d.fecha.month - 1] += d.cumplidos;
    }
    return [
      for (var m = 0; m < 12; m++)
        programados[m] == 0 ? null : (1000 * cumplidos[m] / programados[m]).roundToDouble() / 10,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final etiqueta = texto.labelSmall!.copyWith(color: KaizenColores.textoSecundario);
    if (periodo == Periodo.anio) {
      return _porMes(context, t, texto, etiqueta);
    }
    final conDato = [
      for (final d in dias)
        if (d.cumplimiento != null) d.cumplimiento!,
    ];
    final promedio = conDato.isEmpty ? null : conDato.reduce((a, b) => a + b) / conDato.length;
    final ultimo = dias.lastIndexWhere((d) => d.cumplimiento != null);
    final muchos = dias.length > 31;
    return TarjetaKaizen(
      key: const ValueKey('grafica-cumplimiento'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.progCumplimientoDiario, style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e12),
          if (conDato.isEmpty)
            SizedBox(
              height: 80,
              child: Center(
                child: Text(t.progSinDatos, style: texto.bodyMedium, textAlign: TextAlign.center),
              ),
            )
          else
            Semantics(
              label: t.progGraficaDescripcion(promedio!.round(), conDato.length),
              child: ExcludeSemantics(
                child: Container(
                  height: alto,
                  padding: const EdgeInsets.only(right: KaizenMedidas.e12, top: KaizenMedidas.e4),
                  child: LineChart(
                    duration: Duration.zero,
                    LineChartData(
                      minX: 0,
                      maxX: (dias.length - 1).clamp(1, 400).toDouble(),
                      minY: 0,
                      maxY: 100,
                      lineTouchData: const LineTouchData(enabled: false),
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: 50,
                        getDrawingHorizontalLine: (_) => const FlLine(color: KaizenColores.borde, strokeWidth: 1),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 46,
                            interval: 50,
                            getTitlesWidget: (v, _) => Text('${v.round()} %', style: etiqueta),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 22,
                            interval: 1,
                            getTitlesWidget: (v, _) {
                              final i = v.round();
                              if (v != i || i < 0 || i >= dias.length) {
                                return const SizedBox.shrink();
                              }
                              final e = etiquetaDe(periodo, dias[i].fecha, i);
                              return e == null
                                  ? const SizedBox.shrink()
                                  : Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(e, style: etiqueta),
                                    );
                            },
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: [
                            for (final (i, d) in dias.indexed)
                              if (d.cumplimiento case final c?) FlSpot(i.toDouble(), c) else FlSpot.nullSpot,
                          ],
                          color: colorLinea,
                          barWidth: muchos ? 1.5 : 2.5,
                          isCurved: false,
                          dotData: FlDotData(
                            // Solo el último día con dato lleva su punto (como en el bosquejo).
                            checkToShowDot: (s, _) => s.x == ultimo.toDouble(),
                            getDotPainter: (_, _, _, _) =>
                                FlDotCirclePainter(color: KaizenColores.marino800, radius: 4.5, strokeWidth: 0),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// El año: una barra por mes.
  Widget _porMes(BuildContext context, AppLocalizations t, TextTheme texto, TextStyle etiqueta) {
    final meses = porMes(dias);
    final conDato = [for (final m in meses) ?m];
    final promedio = conDato.isEmpty ? null : conDato.reduce((a, b) => a + b) / conDato.length;
    return TarjetaKaizen(
      key: const ValueKey('grafica-cumplimiento'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.progCumplimientoPorMes, style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e12),
          if (conDato.isEmpty)
            SizedBox(
              height: 80,
              child: Center(
                child: Text(t.progSinDatos, style: texto.bodyMedium, textAlign: TextAlign.center),
              ),
            )
          else
            Semantics(
              label: t.progGraficaDescripcion(promedio!.round(), conDato.length),
              child: ExcludeSemantics(
                child: Container(
                  key: const ValueKey('barras-por-mes'),
                  height: alto,
                  padding: const EdgeInsets.only(right: KaizenMedidas.e4, top: KaizenMedidas.e4),
                  child: BarChart(
                    duration: Duration.zero,
                    BarChartData(
                      minY: 0,
                      maxY: 100,
                      alignment: BarChartAlignment.spaceAround,
                      barTouchData: const BarTouchData(enabled: false),
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: 50,
                        getDrawingHorizontalLine: (_) => const FlLine(color: KaizenColores.borde, strokeWidth: 1),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 46,
                            interval: 50,
                            getTitlesWidget: (v, _) => Text('${v.round()} %', style: etiqueta),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 22,
                            getTitlesWidget: (v, _) => Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                const ['E', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'][v.round()],
                                style: etiqueta,
                              ),
                            ),
                          ),
                        ),
                      ),
                      barGroups: [
                        for (var m = 0; m < 12; m++)
                          BarChartGroupData(
                            x: m,
                            barRods: [
                              BarChartRodData(
                                toY: meses[m] ?? 0,
                                width: 14,
                                color: meses[m] == null ? Colors.transparent : colorLinea,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
