import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../domain/models/analitica.dart';
import '../../../domain/models/conversores.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/fechas.dart';
import '../../../utils/paises_estados.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/mapa_calor.dart';

/// La gráfica de un indicador según su `grafica` (contrato §6.10). Las filas con un valor en `null` (grupos con menos
/// de 5 usuarios) no se dibujan. Cada gráfica lleva su descripción para lectores de pantalla.
class GraficaIndicador extends StatelessWidget {
  const GraficaIndicador({required this.indicador, this.alto = 200, super.key});

  final IndicadorAnalitica indicador;
  final double alto;

  static const Color principal = KaizenColores.marino800;
  static const Color secundario = KaizenColores.azul200;

  /// Las regiones con su nombre corto ("MX Norte"); lo demás, tal cual.
  static String etiqueta(Object? e) => switch (e) {
    'MX-NORTE' || 'MX-CENTRO-SUR' || 'LATAM' => nombreRegion(e! as String),
    final String s => s,
    _ => '',
  };

  /// "58.9" o "58.9 %" según el eje.
  static String numero(double v, {bool porcentaje = false}) {
    final n = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    return porcentaje ? '$n %' : n;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    if (indicador.series.isEmpty) {
      return SizedBox(
        height: 80,
        child: Center(child: Text(t.indicadoresSinDatos, textAlign: TextAlign.center)),
      );
    }
    final g = switch (indicador.grafica) {
      'lineas' => _Lineas(indicador: indicador, alto: alto),
      'boxplot' => _Boxplot(indicador: indicador, alto: alto),
      'barras' => _Barras(indicador: indicador, alto: alto),
      'barras_agrupadas' => _Agrupadas(indicador: indicador, alto: alto),
      'mapa_calor' => _Calor(indicador: indicador),
      'barras_apiladas' => _Apiladas(indicador: indicador),
      _ => SizedBox(height: 80, child: Center(child: Text(t.indicadoresSinDatos))),
    };
    return g;
  }
}

TextStyle _estiloEje(BuildContext context) =>
    Theme.of(context).textTheme.labelSmall!.copyWith(color: KaizenColores.textoSecundario);

bool _esPorcentaje(IndicadorAnalitica i) => (i.ejes['y'] ?? '').contains('%');

Widget _leyenda(BuildContext context, List<(String, Color)> elementos) => Wrap(
  spacing: KaizenMedidas.e16,
  runSpacing: KaizenMedidas.e4,
  children: [
    for (final (texto, color) in elementos)
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(width: 6),
          Text(texto, style: _estiloEje(context)),
        ],
      ),
  ],
);

/// "2026-11-27" → la fecha; `null` si no es una.
DateTime? _fecha(String texto) {
  try {
    return FechaConverter.desdeTexto(texto.length >= 10 ? texto.substring(0, 10) : texto);
  } on FormatException {
    return null;
  }
}

Widget _descrita(String descripcion, Widget grafica) => Semantics(
  label: descripcion,
  child: ExcludeSemantics(child: grafica),
);

FlTitlesData _titulos(
  BuildContext context, {
  required Widget Function(double, TitleMeta) abajo,
  bool izquierda = true,
  double? intervalo,
  bool porcentaje = false,
  double reservadoAbajo = 30,
}) => FlTitlesData(
  topTitles: const AxisTitles(),
  rightTitles: const AxisTitles(),
  leftTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: izquierda,
      reservedSize: 44,
      interval: intervalo,
      getTitlesWidget: (v, m) => v == m.max && v != m.min
          ? const SizedBox.shrink()
          : Text(GraficaIndicador.numero(v, porcentaje: porcentaje), style: _estiloEje(context)),
    ),
  ),
  bottomTitles: AxisTitles(
    sideTitles: SideTitles(showTitles: true, reservedSize: reservadoAbajo, interval: 1, getTitlesWidget: abajo),
  ),
);

FlGridData _rejilla(double? intervalo) => FlGridData(
  drawVerticalLine: false,
  horizontalInterval: intervalo,
  getDrawingHorizontalLine: (_) => const FlLine(color: KaizenColores.borde, strokeWidth: 1),
);

/// I1: el valor diario (claro) y el promedio de 7 días (marino).
class _Lineas extends StatelessWidget {
  const _Lineas({required this.indicador, required this.alto});

  final IndicadorAnalitica indicador;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final s = indicador.series;
    List<FlSpot> puntos(String campo) => [
      for (final (i, f) in s.indexed)
        if (IndicadorAnalitica.valor(f, campo) case final v?) FlSpot(i.toDouble(), v) else FlSpot.nullSpot,
    ];
    final ultimo = IndicadorAnalitica.valor(s.last, 'semanal') ?? IndicadorAnalitica.valor(s.last, 'valor');
    String fecha(int i) => switch (s[i]['etiqueta']) {
      final String e => switch (_fecha(e)) {
        final d? => Fechas.corta(d),
        null => e,
      },
      _ => '',
    };
    final marcas = {0, s.length ~/ 2, s.length - 1};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _descrita(
          t.indicadoresDescripcion(
            indicador.titulo,
            '${fecha(0)} – ${fecha(s.length - 1)}${ultimo == null ? '' : ', ${GraficaIndicador.numero(ultimo, porcentaje: true)}'}',
          ),
          Container(
            height: alto,
            padding: const EdgeInsets.only(right: KaizenMedidas.e16),
            child: LineChart(
              duration: Duration.zero,
              LineChartData(
                minY: 0,
                maxY: 100,
                minX: 0,
                maxX: (s.length - 1).toDouble(),
                lineTouchData: const LineTouchData(enabled: false),
                gridData: _rejilla(25),
                borderData: FlBorderData(show: false),
                titlesData: _titulos(
                  context,
                  intervalo: 25,
                  porcentaje: true,
                  abajo: (v, _) {
                    final i = v.round();
                    if (v != i || !marcas.contains(i)) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(fecha(i), style: _estiloEje(context)),
                    );
                  },
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: puntos('valor'),
                    color: GraficaIndicador.secundario,
                    barWidth: 1.5,
                    dotData: const FlDotData(show: false),
                  ),
                  LineChartBarData(
                    spots: puntos('semanal'),
                    color: GraficaIndicador.principal,
                    barWidth: 2.5,
                    dotData: FlDotData(
                      checkToShowDot: (p, _) => p.x == s.length - 1,
                      getDotPainter: (_, _, _, _) =>
                          FlDotCirclePainter(color: GraficaIndicador.principal, radius: 4, strokeWidth: 0),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: KaizenMedidas.e8),
        _leyenda(context, [
          (t.indicadoresDiario, GraficaIndicador.secundario),
          (t.indicadoresSemanal, GraficaIndicador.principal),
        ]),
      ],
    );
  }
}

/// I2: una caja por categoría (q1–q3, la mediana marcada y los bigotes de mínimo a máximo).
class _Boxplot extends StatelessWidget {
  const _Boxplot({required this.indicador, required this.alto});

  final IndicadorAnalitica indicador;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final filas = [
      for (final f in indicador.series)
        if (['min', 'q1', 'mediana', 'q3', 'max'].every((c) => IndicadorAnalitica.valor(f, c) != null)) f,
    ];
    final maximo = filas.map((f) => IndicadorAnalitica.valor(f, 'max')!).fold<double>(1, math.max);
    return _descrita(
      t.indicadoresDescripcion(
        indicador.titulo,
        [
          for (final f in filas)
            '${GraficaIndicador.etiqueta(f['etiqueta'])}: mediana ${GraficaIndicador.numero(IndicadorAnalitica.valor(f, 'mediana')!)}',
        ].join(', '),
      ),
      Column(
        children: [
          SizedBox(
            height: alto,
            width: double.infinity,
            child: CustomPaint(
              painter: _PintorBoxplot(filas: filas, maximo: maximo),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final f in filas)
                Expanded(
                  child: Text(
                    GraficaIndicador.etiqueta(f['etiqueta']),
                    style: _estiloEje(context),
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PintorBoxplot extends CustomPainter {
  _PintorBoxplot({required this.filas, required this.maximo});

  final List<Map<String, dynamic>> filas;
  final double maximo;

  @override
  void paint(Canvas canvas, Size size) {
    if (filas.isEmpty) {
      return;
    }
    final ancho = size.width / filas.length;
    double y(double v) => size.height - (v / maximo) * (size.height - 4) - 2;
    final bigote = Paint()
      ..color = KaizenColores.marino700
      ..strokeWidth = 1.5;
    final caja = Paint()..color = GraficaIndicador.secundario;
    final mediana = Paint()
      ..color = GraficaIndicador.principal
      ..strokeWidth = 3;
    for (final (i, f) in filas.indexed) {
      final cx = ancho * (i + 0.5);
      final mitad = math.min(22.0, ancho * 0.28);
      double v(String c) => IndicadorAnalitica.valor(f, c)!;
      canvas
        ..drawLine(Offset(cx, y(v('min'))), Offset(cx, y(v('max'))), bigote)
        ..drawLine(Offset(cx - mitad / 2, y(v('max'))), Offset(cx + mitad / 2, y(v('max'))), bigote)
        ..drawLine(Offset(cx - mitad / 2, y(v('min'))), Offset(cx + mitad / 2, y(v('min'))), bigote)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(cx - mitad, y(v('q3')), cx + mitad, math.max(y(v('q1')), y(v('q3')) + 2)),
            const Radius.circular(6),
          ),
          caja,
        )
        ..drawLine(Offset(cx - mitad, y(v('mediana'))), Offset(cx + mitad, y(v('mediana'))), mediana);
    }
  }

  @override
  bool shouldRepaint(_PintorBoxplot old) => old.filas != filas || old.maximo != maximo;
}

/// I3 e I8: una barra por grupo; la mayor en marino.
class _Barras extends StatelessWidget {
  const _Barras({required this.indicador, required this.alto});

  final IndicadorAnalitica indicador;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final filas = [
      for (final f in indicador.series)
        if (IndicadorAnalitica.valor(f, 'valor') != null) f,
    ];
    final pct = _esPorcentaje(indicador);
    final valores = [for (final f in filas) IndicadorAnalitica.valor(f, 'valor')!];
    final maximo = valores.fold<double>(1, math.max);
    final mayor = valores.indexOf(maximo);
    return _descrita(
      t.indicadoresDescripcion(
        indicador.titulo,
        [
          for (final (i, f) in filas.indexed)
            '${GraficaIndicador.etiqueta(f['etiqueta'])}: ${GraficaIndicador.numero(valores[i], porcentaje: pct)}',
        ].join(', '),
      ),
      SizedBox(
        height: alto,
        child: BarChart(
          duration: Duration.zero,
          BarChartData(
            minY: 0,
            maxY: pct ? 100 : maximo * 1.15,
            alignment: BarChartAlignment.spaceAround,
            barTouchData: const BarTouchData(enabled: false),
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            titlesData: _titulos(
              context,
              izquierda: false,
              reservadoAbajo: 36,
              abajo: (v, _) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${GraficaIndicador.etiqueta(filas[v.round()]['etiqueta'])}\n'
                  '${GraficaIndicador.numero(valores[v.round()], porcentaje: pct)}',
                  style: _estiloEje(context),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            barGroups: [
              for (final (i, v) in valores.indexed)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: v,
                      width: 44,
                      color: i == mayor ? GraficaIndicador.principal : GraficaIndicador.secundario,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// I4 (antes y después de aceptar un micro-paso) e I6 (sin y con cápsula): dos barras por grupo.
class _Agrupadas extends StatelessWidget {
  const _Agrupadas({required this.indicador, required this.alto});

  final IndicadorAnalitica indicador;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final s = indicador.series;
    final capsula = s.any((f) => f.containsKey('con_capsula'));
    final (a, b) = capsula ? ('sin_capsula', 'con_capsula') : ('antes', 'despues');
    final (ea, eb) = capsula
        ? (t.indicadoresSinCapsula, t.indicadoresConCapsula)
        : (t.indicadoresAntes, t.indicadoresDespues);
    String corta(Object? e) {
      final x = GraficaIndicador.etiqueta(e);
      // "Subir · constancia alta" → "Subir\nconstancia alta"
      return x.replaceAll(' · ', '\n');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _descrita(
          t.indicadoresDescripcion(
            indicador.titulo,
            [
              for (final f in s)
                '${GraficaIndicador.etiqueta(f['etiqueta'])}: $ea ${_texto(IndicadorAnalitica.valor(f, a))}, '
                    '$eb ${_texto(IndicadorAnalitica.valor(f, b))}',
            ].join('; '),
          ),
          SizedBox(
            height: alto,
            child: BarChart(
              duration: Duration.zero,
              BarChartData(
                minY: 0,
                maxY: 100,
                alignment: BarChartAlignment.spaceAround,
                barTouchData: const BarTouchData(enabled: false),
                gridData: _rejilla(25),
                borderData: FlBorderData(show: false),
                titlesData: _titulos(
                  context,
                  intervalo: 25,
                  porcentaje: true,
                  reservadoAbajo: 36,
                  abajo: (v, _) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      corta(s[v.round()]['etiqueta']),
                      style: _estiloEje(context),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                barGroups: [
                  for (final (i, f) in s.indexed)
                    BarChartGroupData(
                      x: i,
                      barsSpace: 6,
                      barRods: [
                        for (final (campo, color) in [
                          (a, GraficaIndicador.secundario),
                          (b, GraficaIndicador.principal),
                        ])
                          BarChartRodData(
                            toY: IndicadorAnalitica.valor(f, campo) ?? 0,
                            width: 20,
                            color: IndicadorAnalitica.valor(f, campo) == null ? Colors.transparent : color,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: KaizenMedidas.e8),
        _leyenda(context, [(ea, GraficaIndicador.secundario), (eb, GraficaIndicador.principal)]),
      ],
    );
  }

  static String _texto(double? v) => v == null ? '—' : GraficaIndicador.numero(v, porcentaje: true);
}

/// I5: la diferencia promedio de ánimo y energía (1 a 5) en los días con cada categoría cumplida.
class _Calor extends StatelessWidget {
  const _Calor({required this.indicador});

  final IndicadorAnalitica indicador;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final s = indicador.series;
    final filas = <String>{
      for (final f in s)
        if (f['etiqueta'] case final String e) e,
    }.toList();
    const variables = ['animo', 'energia'];
    double? valor(String fila, String variable) =>
        switch (s.where((f) => f['etiqueta'] == fila && f['variable'] == variable).firstOrNull) {
          final f? => IndicadorAnalitica.valor(f, 'valor'),
          null => null,
        };
    return _descrita(
      t.indicadoresDescripcion(
        indicador.titulo,
        [
          for (final f in filas)
            '$f: ${t.indicadoresAnimo} ${MapaCalor.formatoConSigno(valor(f, 'animo') ?? 0)}, '
                '${t.indicadoresEnergia} ${MapaCalor.formatoConSigno(valor(f, 'energia') ?? 0)}',
        ].join('; '),
      ),
      MapaCalor(
        filas: filas,
        columnas: [t.indicadoresAnimo, t.indicadoresEnergia],
        valores: [
          for (final f in filas) [for (final v in variables) valor(f, v)],
        ],
        minimo: -0.6,
        maximo: 0.6,
        altoCelda: 34,
      ),
    );
  }
}

/// I7: por subcategoría, cuántas metas caen en cada zona de la evidencia (barra apilada al 100 %).
class _Apiladas extends StatelessWidget {
  const _Apiladas({required this.indicador});

  final IndicadorAnalitica indicador;

  static const List<(String, Color)> _zonas = [
    ('bajo', KaizenColores.azul200),
    ('optimo', KaizenColores.verdeProgreso),
    ('alto', KaizenColores.rachaChispa),
    ('excesivo', KaizenColores.rachaProfunda),
    ('sin_referencia', KaizenColores.bordeControl),
  ];

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final nombres = {
      'bajo': t.indicadoresZonaBajo,
      'optimo': t.indicadoresZonaOptimo,
      'alto': t.indicadoresZonaAlto,
      'excesivo': t.indicadoresZonaExcesivo,
      'sin_referencia': t.indicadoresZonaSinReferencia,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final f in indicador.series)
          Builder(
            builder: (context) {
              final cuentas = [for (final (z, _) in _zonas) IndicadorAnalitica.valor(f, z) ?? 0];
              final total = cuentas.fold<double>(0, (a, b) => a + b);
              final optimo = total == 0 ? 0 : (cuentas[1] / total * 100).round();
              return Semantics(
                label: '${GraficaIndicador.etiqueta(f['etiqueta'])}: $optimo % ${nombres['optimo']}',
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 118,
                          child: Text(
                            GraficaIndicador.etiqueta(f['etiqueta']),
                            style: _estiloEje(context),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              height: 14,
                              child: Row(
                                children: [
                                  if (total == 0)
                                    Expanded(child: Container(color: KaizenColores.borde))
                                  else
                                    for (final (i, (_, color)) in _zonas.indexed)
                                      if (cuentas[i] > 0)
                                        Expanded(
                                          flex: (cuentas[i] * 1000 / total).round().clamp(1, 1000),
                                          child: Container(color: color),
                                        ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: KaizenMedidas.e8),
        _leyenda(context, [for (final (z, color) in _zonas) (nombres[z]!, color)]),
      ],
    );
  }
}
