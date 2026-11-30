import 'package:flutter/material.dart';

import '../../../domain/models/evidencia.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../core/formatos.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/barra_progreso.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../../habitos/widgets/panel_evidencia.dart';
import '../view_models/progreso_viewmodel.dart';

/// "Tus metas crecieron 18 %" (bosquejo 05): la meta vigente contra la del nivel 1, en promedio. Si bajaron (la
/// Escalera también propone bajar lo excesivo), lo dice así.
class TarjetaCrecimiento extends StatelessWidget {
  const TarjetaCrecimiento({required this.crecimiento, super.key});

  final double crecimiento;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final pct = numero(crecimiento.abs().roundToDouble());
    final sube = crecimiento >= 0;
    return TarjetaKaizen(
      key: const ValueKey('crecimiento-metas'),
      estilo: EstiloTarjeta.destacada,
      relleno: const EdgeInsets.all(KaizenMedidas.e20),
      child: Row(
        children: [
          Icon(sube ? Icons.arrow_upward : Icons.arrow_downward, color: KaizenColores.superficie),
          const SizedBox(width: KaizenMedidas.e16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sube ? t.progMetasCrecieron(pct) : t.progMetasBajaron(pct),
                  style: texto.titleMedium!.copyWith(color: KaizenColores.superficie),
                ),
                Text(t.progDesdeNivel1, style: texto.bodySmall!.copyWith(color: KaizenColores.textoSobreMarino)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Por hábito": el % del periodo de cada hábito y en qué zona de la evidencia está su meta.
class TarjetaPorHabito extends StatelessWidget {
  const TarjetaPorHabito({required this.habitos, required this.titulo, super.key});

  final List<HabitoEnPeriodo> habitos;
  final String titulo;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    return TarjetaKaizen(
      key: const ValueKey('por-habito'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(titulo, style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e12),
          if (habitos.isEmpty) Text(t.progSinHabitos, style: texto.bodyMedium),
          for (final h in habitos)
            Padding(
              padding: const EdgeInsets.only(bottom: KaizenMedidas.e12),
              child: Semantics(
                container: true,
                label: [
                  h.nombre,
                  h.cumplimiento == null ? t.progSinDiasProgramados : t.porcentaje(h.cumplimiento!.round()),
                  if (h.zona case final z?) PanelEvidencia.nombreDe(z, t),
                ].join('. '),
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              h.nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: texto.labelLarge,
                            ),
                          ),
                          Text(
                            h.cumplimiento == null ? '—' : t.porcentaje(h.cumplimiento!.round()),
                            style: texto.labelLarge,
                          ),
                        ],
                      ),
                      // La zona en su propio renglón: en el teléfono no cabe junto al nombre y el %.
                      if (h.zona case final z? when z != ZonaEvidencia.sinReferencia)
                        Row(
                          children: [
                            Icon(PanelEvidencia.iconoDe(z), size: 14, color: PanelEvidencia.colorDe(z)),
                            const SizedBox(width: KaizenMedidas.e4),
                            Flexible(
                              child: Text(
                                PanelEvidencia.nombreDe(z, t),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: texto.labelSmall!.copyWith(color: PanelEvidencia.colorDe(z)),
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: KaizenMedidas.e4),
                      BarraProgreso(valor: (h.cumplimiento ?? 0) / 100),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
