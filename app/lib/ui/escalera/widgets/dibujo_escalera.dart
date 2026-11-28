import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../l10n/gen/app_localizations.dart';
import '../../core/formatos.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../view_models/escalera_viewmodel.dart';

/// La escalera del bosquejo 06: una barra por nivel, con la altura proporcional a la meta.
///
/// - Alcanzados en azul claro; el actual en marino con **"Aquí vas"**; los proyectados claros con borde punteado
///   ("Proyección": aún no existen en la base).
/// - Detrás, la **banda de lo recomendado** (el óptimo de la evidencia, por sesión), en verde suave con su etiqueta.
class DibujoEscalera extends StatelessWidget {
  const DibujoEscalera({required this.escalones, required this.unidad, this.banda, this.alto = 240, super.key});

  final List<Escalon> escalones;
  final String unidad;
  final ({double desde, double hasta})? banda;
  final double alto;

  /// Espacio arriba para "Aquí vas" y la etiqueta de la banda.
  static const double margenSuperior = 34;
  static const double altoMinimoBarra = 56;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final b = banda;
    final maximo = [for (final e in escalones) e.meta, if (b != null) b.hasta].fold<double>(0, math.max);
    final util = alto - margenSuperior;

    /// Altura de una meta: proporcional, con un mínimo para que quepa el texto.
    double altura(double meta) =>
        maximo <= 0 ? altoMinimoBarra : altoMinimoBarra + (util - altoMinimoBarra) * (meta / maximo).clamp(0, 1);

    final descripcion = [
      for (final e in escalones)
        '${t.escaleraNivel(e.nivel)}: ${numero(e.meta)} $unidad'
            '${e.estado == EstadoEscalon.actual ? ' (${t.escaleraAquiVas})' : ''}'
            '${e.estado == EstadoEscalon.proyectado ? ' (${t.escaleraProyeccion})' : ''}',
      if (b != null) '${t.escaleraRecomendado}: ${numero(b.desde)}–${numero(b.hasta)} $unidad',
    ].join('. ');

    return Semantics(
      label: descripcion,
      child: ExcludeSemantics(
        child: SizedBox(
          height: alto,
          child: LayoutBuilder(
            builder: (context, limites) {
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  if (b != null)
                    Positioned(
                      key: const ValueKey('banda-recomendada'),
                      left: 0,
                      right: 0,
                      bottom: b.desde <= 0 ? 0 : altura(b.desde),
                      height: math.max(6, altura(b.hasta) - (b.desde <= 0 ? 0 : altura(b.desde))),
                      child: Container(
                        decoration: BoxDecoration(
                          color: KaizenColores.verdeProgresoFondo.withValues(alpha: 0.9),
                          border: const Border.symmetric(
                            horizontal: BorderSide(color: KaizenColores.verdeProgreso, width: 1),
                          ),
                        ),
                        alignment: Alignment.topRight,
                        padding: const EdgeInsets.only(right: KaizenMedidas.e4, top: 2),
                        child: Text(
                          '${t.escaleraRecomendado} ${numero(b.desde)}–${numero(b.hasta)}',
                          style: texto.labelSmall!.copyWith(color: KaizenColores.verdeProgreso),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (i, e) in escalones.indexed) ...[
                          if (i > 0) const SizedBox(width: KaizenMedidas.e8),
                          Expanded(
                            child: _Barra(escalon: e, alto: altura(e.meta), unidad: unidad),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Barra extends StatelessWidget {
  const _Barra({required this.escalon, required this.alto, required this.unidad});

  final Escalon escalon;
  final double alto;
  final String unidad;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final e = escalon;
    final actual = e.estado == EstadoEscalon.actual;
    final proyectado = e.estado == EstadoEscalon.proyectado;
    final fondo = switch (e.estado) {
      EstadoEscalon.alcanzado => KaizenColores.azul200,
      EstadoEscalon.actual => KaizenColores.marino800,
      EstadoEscalon.proyectado => KaizenColores.azul50.withValues(alpha: 0.85),
    };
    final color = actual ? KaizenColores.superficie : KaizenColores.texto;
    final barra = Container(
      key: ValueKey('escalon-${e.nivel}'),
      height: alto,
      decoration: BoxDecoration(color: fondo, borderRadius: KaizenMedidas.bordeControl),
      padding: const EdgeInsets.all(KaizenMedidas.e8),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(t.escaleraNivel(e.nivel), style: texto.labelMedium!.copyWith(color: color)),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${numero(e.meta)} $unidad',
              style: texto.bodySmall!.copyWith(color: actual ? KaizenColores.azul200 : KaizenColores.textoSecundario),
            ),
          ),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (actual)
          Center(
            child: Container(
              margin: const EdgeInsets.only(bottom: KaizenMedidas.e4),
              padding: const EdgeInsets.symmetric(horizontal: KaizenMedidas.e8, vertical: 3),
              decoration: const BoxDecoration(
                color: KaizenColores.naranjaRacha,
                borderRadius: BorderRadius.all(Radius.circular(999)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(t.escaleraAquiVas, style: texto.labelSmall!.copyWith(color: KaizenColores.superficie)),
              ),
            ),
          ),
        if (proyectado) CustomPaint(foregroundPainter: _BordePunteado(), child: barra) else barra,
      ],
    );
  }
}

/// Borde punteado de los niveles proyectados (aún no son metas).
class _BordePunteado extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()
      ..color = KaizenColores.bordeControl
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final camino = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10)));
    for (final m in camino.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), pincel);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BordePunteado oldDelegate) => false;
}
