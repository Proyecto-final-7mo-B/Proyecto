import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../domain/models/laboratorio.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/fechas.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/tarjeta_kaizen.dart';

/// "Tu ánimo y energía por semana · últimos 30 días": barras con el promedio de ánimo y de energía (1 a 5) de cada
/// semana (lunes a domingo) que toca los últimos 30 días, y abajo los promedios del mes. Las semanas sin señal quedan
/// vacías.
///
/// Antes eran dos líneas de 30 puntos; se cambiaron a barras por semana porque se leían mal (revisión de Jael,
/// 29-nov). Reemplaza a "Energía según hábito" del bosquejo 07: el contrato no da la energía por hábito, y la app no
/// calcula asociaciones por su cuenta (eso lo hace el ETL y llega en las perspectivas).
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

  /// Las semanas (lunes) que tocan el rango, con el promedio de ánimo y energía de sus señales dentro del rango;
  /// `null` en las semanas sin señal.
  static List<({DateTime lunes, double? animo, double? energia, int dias})> porSemana(
    List<Senal> senales,
    DateTime desde,
    DateTime hasta,
  ) {
    final semanas = <({DateTime lunes, double? animo, double? energia, int dias})>[];
    for (var lunes = Fechas.inicioSemana(desde); !lunes.isAfter(hasta); lunes = lunes.add(const Duration(days: 7))) {
      final domingo = lunes.add(const Duration(days: 6));
      final dentro = [
        for (final x in senales)
          if (!x.fecha.isBefore(lunes) &&
              !x.fecha.isAfter(domingo) &&
              !x.fecha.isBefore(desde) &&
              !x.fecha.isAfter(hasta))
            x,
      ];
      double? promedio(int Function(Senal) v) =>
          dentro.isEmpty ? null : dentro.map(v).reduce((a, b) => a + b) / dentro.length;
      semanas.add((
        lunes: lunes,
        animo: promedio((x) => x.animo),
        energia: promedio((x) => x.energia),
        dias: dentro.length,
      ));
    }
    return semanas;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final etiqueta = texto.labelSmall!.copyWith(color: KaizenColores.textoSecundario);
    final a = promedioAnimo?.toStringAsFixed(1);
    final e = promedioEnergia?.toStringAsFixed(1);
    final semanas = porSemana(senales, _desde, hasta);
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
                _Leyenda(color: colorEnergia, texto: t.labEnergia),
              ],
            ),
            const SizedBox(height: KaizenMedidas.e12),
            Semantics(
              label: t.labTendenciaDescripcion(a ?? '-', e ?? '-'),
              child: ExcludeSemantics(
                child: SizedBox(
                  key: const ValueKey('barras-senales'),
                  height: alto,
                  child: BarChart(
                    duration: Duration.zero,
                    BarChartData(
                      minY: 0,
                      maxY: 5,
                      alignment: BarChartAlignment.spaceAround,
                      barTouchData: const BarTouchData(enabled: false),
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: 1,
                        getDrawingHorizontalLine: (_) => const FlLine(color: KaizenColores.borde, strokeWidth: 1),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: 1,
                            getTitlesWidget: (v, _) =>
                                v < 1 ? const SizedBox.shrink() : Text('${v.round()}', style: etiqueta),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            getTitlesWidget: (v, _) {
                              final i = v.round();
                              if (i < 0 || i >= semanas.length) {
                                return const SizedBox.shrink();
                              }
                              final inicio = semanas[i].lunes.isBefore(_desde) ? _desde : semanas[i].lunes;
                              return Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(Fechas.corta(inicio), style: etiqueta),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: [
                        for (final (i, x) in semanas.indexed)
                          BarChartGroupData(
                            x: i,
                            barsSpace: 4,
                            barRods: [_barra(x.animo, colorAnimo), _barra(x.energia, colorEnergia)],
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

/// Una barra de la semana; sin señal queda vacía.
BarChartRodData _barra(double? valor, Color color) => BarChartRodData(
  toY: valor ?? 0,
  width: 12,
  color: valor == null ? Colors.transparent : color,
  borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
);

/// La muestra de color de la leyenda (las barras van en el mismo orden: ánimo a la izquierda, energía a la derecha).
class _Leyenda extends StatelessWidget {
  const _Leyenda({required this.color, required this.texto});

  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
      const SizedBox(width: KaizenMedidas.e8),
      Text(texto, style: Theme.of(context).textTheme.labelMedium),
    ],
  );
}
