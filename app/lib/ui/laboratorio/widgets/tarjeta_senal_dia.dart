import 'package:flutter/material.dart';

import '../../../l10n/gen/app_localizations.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/iconos.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../view_models/laboratorio_viewmodel.dart';

/// "Señal de hoy" (bosquejo 07): ánimo y energía de 1 a 5 y "Guardar señal". Sin consentimiento, explica para qué
/// sirve y ofrece activarla (el diálogo lo abre la pantalla).
class TarjetaSenalDia extends StatelessWidget {
  const TarjetaSenalDia({required this.vm, required this.onGuardar, required this.onActivar, super.key});

  final LaboratorioViewModel vm;
  final VoidCallback onGuardar;
  final VoidCallback onActivar;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    if (vm.consiente == false) {
      return TarjetaKaizen(
        key: const ValueKey('senal-apagada'),
        relleno: const EdgeInsets.all(KaizenMedidas.e20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(KaizenIconos.laboratorio, color: KaizenColores.tealBienestar),
                const SizedBox(width: KaizenMedidas.e12),
                Expanded(child: Text(t.labSenalApagada, style: texto.titleMedium)),
              ],
            ),
            const SizedBox(height: KaizenMedidas.e8),
            Text(t.labSenalApagadaDetalle, style: texto.bodyMedium),
            const SizedBox(height: KaizenMedidas.e16),
            FilledButton(onPressed: vm.activarSenales.ejecutando ? null : onActivar, child: Text(t.labActivar)),
          ],
        ),
      );
    }
    return TarjetaKaizen(
      key: const ValueKey('senal-dia'),
      relleno: const EdgeInsets.all(KaizenMedidas.e20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text(t.labSenalHoy, style: texto.titleMedium)),
              ),
              if (vm.guardadaHoy)
                Row(
                  key: const ValueKey('senal-guardada'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(KaizenIconos.cumplido, size: 18, color: KaizenColores.verdeProgreso),
                    const SizedBox(width: KaizenMedidas.e4),
                    Text(t.labSenalGuardada, style: texto.labelLarge!.copyWith(color: KaizenColores.verdeProgreso)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: KaizenMedidas.e16),
          _FilaEscala(clave: 'animo', etiqueta: t.labAnimo, valor: vm.animo, onElegir: vm.elegirAnimo),
          const SizedBox(height: KaizenMedidas.e12),
          _FilaEscala(clave: 'energia', etiqueta: t.labEnergia, valor: vm.energia, onElegir: vm.elegirEnergia),
          const SizedBox(height: KaizenMedidas.e8),
          Text(t.labEscala, style: texto.bodySmall),
          if (!vm.guardadaHoy) ...[
            const SizedBox(height: KaizenMedidas.e16),
            FilledButton(
              key: const ValueKey('guardar-senal'),
              onPressed: vm.puedeGuardar && !vm.guardarSenal.ejecutando ? onGuardar : null,
              child: Text(t.labGuardarSenal),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Ánimo  [1][2][3][4][5]": el elegido va en marino.
class _FilaEscala extends StatelessWidget {
  const _FilaEscala({required this.clave, required this.etiqueta, required this.valor, required this.onElegir});

  final String clave;
  final String etiqueta;
  final int? valor;
  final ValueChanged<int> onElegir;

  static const double lado = 48;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    return Row(
      children: [
        SizedBox(width: 72, child: Text(etiqueta, style: texto.titleSmall)),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var n = 1; n <= 5; n++)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: _Boton(
                      key: ValueKey('$clave-$n'),
                      numero: n,
                      elegido: valor == n,
                      etiqueta: t.labValor(etiqueta, n),
                      onTap: () => onElegir(n),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Boton extends StatelessWidget {
  const _Boton({required this.numero, required this.elegido, required this.etiqueta, required this.onTap, super.key});

  final int numero;
  final bool elegido;
  final String etiqueta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: elegido,
      label: etiqueta,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _FilaEscala.lado, minHeight: _FilaEscala.lado),
        child: Material(
          color: elegido ? KaizenColores.marino800 : KaizenColores.superficie,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KaizenMedidas.radioControl),
            side: BorderSide(color: elegido ? KaizenColores.marino800 : KaizenColores.bordeControl),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(KaizenMedidas.radioControl),
            onTap: onTap,
            child: SizedBox(
              height: _FilaEscala.lado,
              child: Center(
                child: Text(
                  '$numero',
                  style: texto.titleMedium!.copyWith(color: elegido ? KaizenColores.superficie : KaizenColores.texto),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
