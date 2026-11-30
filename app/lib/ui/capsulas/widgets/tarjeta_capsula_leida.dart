import 'package:flutter/material.dart';

import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/fechas.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/iconos.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../view_models/capsulas_viewmodel.dart';

/// La cápsula abierta (bosquejo de escritorio 08): "Abierta · Tomar agua · racha de 7 días", el mensaje, la foto si
/// está en este teléfono y "Escrita el … · Guardada cifrada".
class TarjetaCapsulaLeida extends StatelessWidget {
  const TarjetaCapsulaLeida({required this.leida, required this.onCerrar, super.key});

  final CapsulaLeida leida;
  final VoidCallback onCerrar;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final c = leida.capsula;
    final foto = leida.foto;
    return Semantics(
      container: true,
      liveRegion: true,
      child: TarjetaKaizen(
        estilo: EstiloTarjeta.destacada,
        relleno: const EdgeInsets.fromLTRB(KaizenMedidas.e24, KaizenMedidas.e12, KaizenMedidas.e8, KaizenMedidas.e24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(KaizenIconos.capsulaAbierta, color: KaizenColores.naranjaClaro, size: 20),
                const SizedBox(width: KaizenMedidas.e8),
                Expanded(
                  child: Text(
                    t.capEncabezadoLeida(c.habitoNombre, c.rachaObjetivo),
                    style: texto.labelLarge!.copyWith(color: KaizenColores.textoSobreMarino),
                  ),
                ),
                IconButton(
                  key: const ValueKey('cerrar-leida'),
                  tooltip: t.cerrar,
                  onPressed: onCerrar,
                  icon: const Icon(Icons.close, color: KaizenColores.textoSobreMarino),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: KaizenMedidas.e16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: KaizenMedidas.e8),
                  SelectableText(
                    leida.mensaje,
                    key: const ValueKey('mensaje-leido'),
                    style: texto.titleLarge!.copyWith(color: KaizenColores.superficie),
                  ),
                  if (foto != null) ...[
                    const SizedBox(height: KaizenMedidas.e16),
                    ClipRRect(
                      borderRadius: KaizenMedidas.bordeControl,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: Image.memory(
                          foto,
                          key: const ValueKey('foto-leida'),
                          fit: BoxFit.cover,
                          semanticLabel: t.capFotoDeCapsula,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: KaizenMedidas.e16),
                  Text(
                    t.capEscritaEl(Fechas.diaYMes(c.creadaEn.toLocal().day, c.creadaEn.toLocal().month)),
                    style: texto.bodySmall!.copyWith(color: KaizenColores.textoSobreMarino),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
