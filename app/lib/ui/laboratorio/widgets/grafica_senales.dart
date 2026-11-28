import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../domain/models/laboratorio.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/fechas.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/tarjeta_kaizen.dart';

/// "Tu ánimo y energía · últimos 30 días": dos líneas de 1 a 5 (los días sin señal quedan en blanco) y los promedios.
///
/// Reemplaza a "Energía según hábito" del bosquejo 07: el contrato no da la energía por hábito, y la app no calcula
/// asociaciones por su cuenta (eso lo hace el ETL y llega en las perspectivas).
class GraficaSenales extends StatelessWidget {
  const GraficaSenales({
    required this.senales,
    required this.hasta,
    required this.dias,
    this.promedioAnimo,
    this.promedioEnergia,
    this.alto = 200,
    super.key,
  });

  final List<Senal> senales;
  final DateTime hasta;
  final int dias;
  final double? promedioAnimo;
  final double? promedioEnergia;
  final double alto;

  static const Color colorAnimo = KaizenColores.azul600;
  static const Color colorEnergia = KaizenColores.tealBienestar;

  DateTime get _desde => hasta.subtract(Duration(days: dias - 1));

  /// Un punto por día (x = 0 es el primer día); los días sin señal cortan la línea.
  List<FlSpot> _puntos(int Function(Senal s) valor) {
    final porDia = {for (final s in senales) s.fecha.difference(_desde).inDays: s};
    return [
      for (var i = 0; i < dias; i++)
        if (porDia[i] case final s?) FlSpot(i.toDouble(), valor(s).toDouble()) else FlSpot.nullSpot,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final etiqueta = texto.labelSmall!.copyWith(color: KaizenColores.textoSecundario);
    final a = promedioAnimo?.toStringAsFixed(1);
    final e = promedioEnergia?.toStringAsFixed(1);
    return TarjetaKaizen(
      key: const ValueKey('tendencia-senales'),
      relleno: const EdgeInsets.all(KaizenMedidas.e20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.labTendencia, style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e12),
          if (senales.length < 2)
            SizedBox(
              height: 80,
              child: Center(
                child: Text(t.labTendenciaVacia, style: texto.bodyMedium, textAlign: TextAlign.center),
              ),
            )
          else ...[
            Row(
              children: [
                _Leyenda(color: colorAnimo, texto: t.labAnimo),
                const SizedBox(width: KaizenMedidas.e16),
                _Leyenda(color: colorEnergia, texto: t.labEnergia, punteada: true),
              ],
            ),
            const SizedBox(height: KaizenMedidas.e12),
            Semantics(
              label: t.labTendenciaDescripcion(a ?? '-', e ?? '-'),
              child: ExcludeSemantics(
                child: Container(
                  height: alto,
                  // Aire a la derecha para que la fecha de hoy no se corte.
                  padding: const EdgeInsets.only(right: KaizenMedidas.e16),
                  child: LineChart(
                    duration: Duration.zero,
                    LineChartData(
                      minX: 0,
                      maxX: (dias - 1).toDouble(),
                      minY: 1,
                      maxY: 5,
                      lineTouchData: const LineTouchData(enabled: false),
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: 1,
                        getDrawingHorizontalLine: (_) => const FlLine(color: KaizenColores.borde, strokeWidth: 1),
                      ),
                      borderData: FlBorderData(
                        show: true,
                        border: const Border(
                          left: BorderSide(color: KaizenColores.bordeControl),
                          bottom: BorderSide(color: KaizenColores.bordeControl),
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: 1,
                            getTitlesWidget: (v, _) => Text('${v.round()}', style: etiqueta),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: 1,
                            getTitlesWidget: (v, _) {
                              final i = v.round();
                              // Una fecha por semana, contando desde hoy hacia atrás.
                              if (v != i || (dias - 1 - i) % 7 != 0) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(Fechas.corta(_desde.add(Duration(days: i))), style: etiqueta),
                              );
                            },
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: _puntos((s) => s.animo),
                          color: colorAnimo,
                          barWidth: 2.5,
                          dotData: FlDotData(
                            getDotPainter: (_, _, _, _) =>
                                FlDotCirclePainter(color: colorAnimo, radius: 3, strokeWidth: 0),
                          ),
                        ),
                        LineChartBarData(
                          spots: _puntos((s) => s.energia),
                          color: colorEnergia,
                          barWidth: 2.5,
                          dashArray: const [6, 4],
                          dotData: FlDotData(
                            getDotPainter: (_, _, _, _) =>
                                FlDotSquarePainter(color: colorEnergia, size: 6, strokeWidth: 0),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: KaizenMedidas.e12),
            Text(
              t.labPromedios(a ?? '-', e ?? '-', senales.length),
              key: const ValueKey('promedios-senales'),
              style: texto.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// La muestra de color de la leyenda; la energía va punteada para no depender solo del color (WCAG 1.4.1).
class _Leyenda extends StatelessWidget {
  const _Leyenda({required this.color, required this.texto, this.punteada = false});

  final Color color;
  final String texto;
  final bool punteada;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 22,
        height: 10,
        child: Row(
          children: punteada
              ? [
                  Container(width: 8, height: 3, color: color),
                  const SizedBox(width: 6),
                  Container(width: 8, height: 3, color: color),
                ]
              : [Expanded(child: Container(height: 3, color: color))],
        ),
      ),
      const SizedBox(width: KaizenMedidas.e8),
      Text(texto, style: Theme.of(context).textTheme.labelMedium),
    ],
  );
}
