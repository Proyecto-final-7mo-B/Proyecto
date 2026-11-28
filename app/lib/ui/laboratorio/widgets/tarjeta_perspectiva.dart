import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/models/evidencia.dart';
import '../../../domain/models/laboratorio.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/rutas.dart';
import '../../core/formatos.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/iconos.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/tarjeta_kaizen.dart';

/// Cómo se ve una perspectiva: ícono, color, título, el número grande y la nota de abajo.
typedef VistaPerspectiva = ({IconData icono, Color color, String titulo, String? valor, String? pie});

/// Una perspectiva del Laboratorio (bosquejo 07): ícono, título, el texto de la API, el número grande y los hábitos
/// relacionados (cada uno abre su detalle). El texto viene de la API; la app no inventa asociaciones.
class TarjetaPerspectiva extends StatelessWidget {
  const TarjetaPerspectiva({required this.perspectiva, super.key});

  final Perspectiva perspectiva;

  static String _conSigno(double v) => '${v >= 0 ? '+' : '−'}${v.abs().toStringAsFixed(1)}';

  static String _franja(String? f, AppLocalizations t) => switch (f) {
    'manana' => t.labFranjaManana,
    'tarde' => t.labFranjaTarde,
    'noche' => t.labFranjaNoche,
    _ => f ?? '',
  };

  static (IconData, Color) _zona(ZonaEvidencia? z) => switch (z) {
    ZonaEvidencia.optimo => (Icons.verified_outlined, KaizenColores.verdeProgreso),
    ZonaEvidencia.alto || ZonaEvidencia.excesivo => (Icons.info_outline, KaizenColores.avisoTexto),
    _ => (KaizenIconos.actividad, KaizenColores.azul600),
  };

  static String zonaTexto(ZonaEvidencia? z, AppLocalizations t) => switch (z) {
    ZonaEvidencia.bajo => t.zonaBajo,
    ZonaEvidencia.optimo => t.zonaOptimo,
    ZonaEvidencia.alto => t.zonaAlto,
    ZonaEvidencia.excesivo => t.zonaExcesivo,
    _ => '',
  };

  /// La vista de cada tipo del contrato (§6.8); un tipo nuevo se ve con su texto y nada más.
  static VistaPerspectiva vista(Perspectiva p, AppLocalizations t) {
    final categoria = p.categoria ?? '';
    return switch (p.tipo) {
      TipoPerspectiva.asociacion => (
        icono: p.variable == 'animo' ? Icons.sentiment_satisfied_outlined : Icons.bolt_outlined,
        color: KaizenColores.tealBienestar,
        titulo: t.labAsociacionTitulo(categoria, p.variable == 'animo' ? t.labAnimoMinuscula : t.labEnergiaMinuscula),
        valor: p.delta == null ? null : _conSigno(p.delta!),
        pie: p.diasCon == null || p.diasSin == null ? null : t.labDiasDeDatos(p.diasCon! + p.diasSin!),
      ),
      TipoPerspectiva.franjaHoraria => (
        icono: KaizenIconos.reloj,
        color: KaizenColores.azul600,
        titulo: t.labFranjaTitulo,
        valor: _franja(p.franja, t),
        pie: categoria.isEmpty ? null : categoria,
      ),
      TipoPerspectiva.riesgoAbandono => (
        icono: Icons.trending_down,
        color: KaizenColores.avisoTexto,
        titulo: t.labRiesgoTitulo,
        valor: p.cumplimiento7d == null ? null : '${p.cumplimiento7d!.round()} %',
        pie: t.labRiesgoPie,
      ),
      TipoPerspectiva.capsulaCercana => (
        icono: KaizenIconos.capsulas,
        color: KaizenColores.naranjaRacha,
        titulo: t.labCapsulaTitulo,
        valor: p.diasRestantes == null ? null : t.labDias(p.diasRestantes!),
        pie: p.rachaObjetivo == null ? null : t.labCapsulaPie(p.rachaObjetivo!),
      ),
      TipoPerspectiva.rangoEvidencia => (
        icono: _zona(p.zona).$1,
        color: _zona(p.zona).$2,
        titulo: t.labRangoTitulo(p.subcategoria ?? categoria),
        valor: p.volumen == null ? null : numero(p.volumen!),
        pie: p.optimoDesde == null || p.optimoHasta == null
            ? zonaTexto(p.zona, t)
            : '${t.labRangoPie(numero(p.optimoDesde!), numero(p.optimoHasta!))} · ${zonaTexto(p.zona, t)}',
      ),
      TipoPerspectiva.habitoFormado => (
        icono: KaizenIconos.hito,
        color: KaizenColores.verdeProgreso,
        titulo: t.labFormadoTitulo,
        valor: p.dias == null ? null : t.labDias(p.dias!),
        pie: t.labFormadoPie,
      ),
      TipoPerspectiva.desconocido => (
        icono: KaizenIconos.laboratorio,
        color: KaizenColores.tealBienestar,
        titulo: categoria.isEmpty ? t.labOtraTitulo : categoria,
        valor: null,
        pie: null,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final p = perspectiva;
    final v = vista(p, t);
    final escalera = p.tipo == TipoPerspectiva.riesgoAbandono && p.habitos.length == 1;
    return TarjetaKaizen(
      key: ValueKey('perspectiva-${p.tipo.name}-${p.habitos.firstOrNull?.id ?? p.categoria}'),
      relleno: const EdgeInsets.all(KaizenMedidas.e16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: KaizenMedidas.ladoIconoHabito,
                  height: KaizenMedidas.ladoIconoHabito,
                  decoration: BoxDecoration(
                    color: KaizenColores.azul50,
                    borderRadius: BorderRadius.circular(KaizenMedidas.radioControl),
                  ),
                  child: Icon(v.icono, color: v.color),
                ),
                const SizedBox(width: KaizenMedidas.e12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(v.titulo, style: texto.titleSmall),
                      const SizedBox(height: 2),
                      Text(p.texto, style: texto.bodySmall!.copyWith(color: KaizenColores.textoSecundario)),
                      if (p.tipo == TipoPerspectiva.rangoEvidencia && p.cita != null && p.cita != p.texto) ...[
                        const SizedBox(height: 2),
                        Text(p.cita!, style: texto.bodySmall),
                      ],
                      if (v.pie != null && v.pie!.isNotEmpty) ...[
                        const SizedBox(height: KaizenMedidas.e4),
                        Text(v.pie!, style: texto.labelMedium!.copyWith(color: KaizenColores.azul600)),
                      ],
                    ],
                  ),
                ),
                if (v.valor != null) ...[
                  const SizedBox(width: KaizenMedidas.e8),
                  Text(v.valor!, style: texto.headlineSmall!.copyWith(color: KaizenColores.texto)),
                ],
              ],
            ),
          ),
          if (p.habitos.isNotEmpty || escalera) ...[
            const SizedBox(height: KaizenMedidas.e8),
            Wrap(
              spacing: KaizenMedidas.e8,
              runSpacing: KaizenMedidas.e4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final h in p.habitos)
                  ActionChip(
                    label: Text(h.nombre),
                    tooltip: t.labVerHabito(h.nombre),
                    onPressed: () => context.push(Rutas.habito(h.id)),
                  ),
                if (escalera)
                  TextButton(
                    onPressed: () => context.push(Rutas.escaleraHabito(p.habitos.single.id)),
                    child: Text(t.labVerEscalera),
                  ),
                if (p.tipo == TipoPerspectiva.capsulaCercana)
                  TextButton(onPressed: () => context.push(Rutas.capsulas), child: Text(t.tituloCapsulas)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
