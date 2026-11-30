import 'package:flutter/material.dart';

import '../../../domain/models/progreso.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/barra_progreso.dart';
import '../../core/widgets/tarjeta_kaizen.dart';

/// "Mejores rachas" / "Rachas por categoría" (bosquejo 05): la racha máxima de cada categoría. En el teléfono, barras
/// horizontales con el número; en escritorio, columnas (la más larga en marino).
class RachasPorCategoria extends StatelessWidget {
  const RachasPorCategoria({required this.rachas, this.columnas = false, super.key});

  final List<MejorRacha> rachas;
  final bool columnas;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final lista = [...rachas]..sort((a, b) => b.rachaMaxima.compareTo(a.rachaMaxima));
    final maximo = lista.isEmpty ? 1 : lista.first.rachaMaxima.clamp(1, 1 << 30);
    Widget cuerpo;
    if (lista.isEmpty) {
      cuerpo = Text(t.progSinRachas, style: texto.bodyMedium);
    } else if (columnas) {
      cuerpo = SizedBox(
        height: 220,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, r) in lista.indexed)
              Expanded(
                child: Semantics(
                  label: t.progRachaCategoria(r.categoria, r.rachaMaxima),
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: KaizenMedidas.e8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${r.rachaMaxima}',
                            style: texto.labelLarge!.copyWith(color: KaizenColores.naranjaRacha),
                          ),
                          const SizedBox(height: KaizenMedidas.e4),
                          Flexible(
                            child: FractionallySizedBox(
                              heightFactor: (r.rachaMaxima / maximo).clamp(0.04, 1.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: i == 0 ? KaizenColores.marino800 : KaizenColores.azul200,
                                  borderRadius: KaizenMedidas.bordeCelda,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: KaizenMedidas.e8),
                          Text(
                            r.categoria,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: texto.labelSmall!.copyWith(color: KaizenColores.textoSecundario),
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
    } else {
      cuerpo = Column(
        children: [
          for (final r in lista)
            Padding(
              padding: const EdgeInsets.only(bottom: KaizenMedidas.e12),
              child: Semantics(
                label: t.progRachaCategoria(r.categoria, r.rachaMaxima),
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(r.categoria, style: texto.labelLarge)),
                          Text(
                            '${r.rachaMaxima}',
                            style: texto.labelLarge!.copyWith(color: KaizenColores.naranjaRacha),
                          ),
                        ],
                      ),
                      const SizedBox(height: KaizenMedidas.e4),
                      BarraProgreso(valor: r.rachaMaxima / maximo, color: KaizenColores.azul600),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return TarjetaKaizen(
      key: const ValueKey('rachas-categoria'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(columnas ? t.progRachasPorCategoria : t.progMejoresRachas, style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e16),
          cuerpo,
        ],
      ),
    );
  }
}
