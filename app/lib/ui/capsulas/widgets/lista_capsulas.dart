import 'package:flutter/material.dart';

import '../../../domain/models/capsula.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/fechas.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/iconos.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/barra_progreso.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../view_models/capsulas_viewmodel.dart';

/// "Mis cápsulas": las listas para abrir (botón "Abrir"), las selladas con su barra y las abiertas ("Leer").
class ListaCapsulas extends StatelessWidget {
  const ListaCapsulas({required this.vm, required this.onAbrir, super.key});

  final CapsulasViewModel vm;
  final ValueChanged<String> onAbrir;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(t.capMisCapsulas, style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: KaizenMedidas.e12),
        if (vm.capsulas.isEmpty)
          EstadoVacio(
            key: const ValueKey('sin-capsulas'),
            icono: KaizenIconos.capsulas,
            titulo: t.capSinCapsulas,
            mensaje: t.capSinCapsulasDetalle,
          )
        else
          for (final (i, c) in vm.capsulas.indexed) ...[
            if (i > 0) const SizedBox(height: KaizenMedidas.e8),
            FilaCapsula(capsula: c, abriendo: vm.abrir.ejecutando, onAbrir: () => onAbrir(c.id)),
          ],
      ],
    );
  }
}

/// Un renglón de "Mis cápsulas".
class FilaCapsula extends StatelessWidget {
  const FilaCapsula({required this.capsula, required this.abriendo, required this.onAbrir, super.key});

  final Capsula capsula;
  final bool abriendo;
  final VoidCallback onAbrir;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final c = capsula;
    final abierta = c.estado == EstadoCapsula.abierta;
    final lista = !abierta && c.sePuedeAbrir;
    final detalle = abierta
        ? t.capAbiertaEl(_dia(c.abiertaEn ?? c.creadaEn))
        : lista
        ? t.capLista(c.rachaObjetivo)
        : t.capProgreso(c.progreso, c.rachaObjetivo);
    final Widget derecha;
    if (lista) {
      derecha = FilledButton(
        key: ValueKey('abrir-${c.id}'),
        onPressed: abriendo ? null : onAbrir,
        style: FilledButton.styleFrom(backgroundColor: KaizenColores.naranjaRacha, minimumSize: const Size(88, 44)),
        child: Text(t.capAbrir),
      );
    } else if (abierta) {
      derecha = TextButton(key: ValueKey('leer-${c.id}'), onPressed: abriendo ? null : onAbrir, child: Text(t.capLeer));
    } else {
      derecha = SizedBox(
        width: 96,
        child: BarraProgreso(
          valor: c.rachaObjetivo == 0 ? 0 : c.progreso / c.rachaObjetivo,
          color: KaizenColores.naranjaRacha,
          etiquetaSemantica: t.capProgreso(c.progreso, c.rachaObjetivo),
        ),
      );
    }
    return TarjetaKaizen(
      key: ValueKey('capsula-${c.id}'),
      // Una sellada también se puede tocar: la API dice si ya alcanzó (409 "Racha X de Y" si no).
      onTap: !lista && !abierta && !abriendo ? onAbrir : null,
      etiquetaSemantica: !lista && !abierta ? '${c.habitoNombre}. $detalle. ${t.capVerSiSePuede}' : null,
      relleno: const EdgeInsets.symmetric(horizontal: KaizenMedidas.e16, vertical: KaizenMedidas.e12),
      child: Row(
        children: [
          Icon(
            lista || abierta ? KaizenIconos.capsulaAbierta : KaizenIconos.capsulaSellada,
            color: KaizenColores.naranjaRacha,
          ),
          const SizedBox(width: KaizenMedidas.e12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.habitoNombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: texto.titleSmall),
                Text(
                  detalle,
                  style: texto.bodySmall!.copyWith(
                    color: lista ? KaizenColores.naranjaRacha : KaizenColores.textoSecundario,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: KaizenMedidas.e12),
          derecha,
        ],
      ),
    );
  }
}

/// "25 de noviembre" (en la hora local).
String _dia(DateTime instante) {
  final d = instante.toLocal();
  return Fechas.diaYMes(d.day, d.month);
}
