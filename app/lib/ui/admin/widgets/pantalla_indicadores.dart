import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/admin/admin_repository.dart';
import '../../../data/services/api/errores_api.dart';
import '../../../domain/models/analitica.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/rutas.dart';
import '../../../utils/fechas.dart';
import '../../../utils/result.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/aviso_kaizen.dart';
import '../../core/widgets/boton_volver.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/mensaje_error.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../view_models/indicadores_viewmodel.dart';
import 'graficas_indicadores.dart';
import 'pantalla_panel_admin.dart';

/// `/admin/indicadores` (Paso 17, bosquejo 10; solo escritorio y web): los indicadores I1–I8 del ETL, cada uno con
/// su pregunta, su gráfica, el periodo y, si hace falta, la nota de por qué falta un grupo (k ≥ 5).
class PantallaIndicadores extends StatefulWidget {
  const PantallaIndicadores({super.key});

  @override
  State<PantallaIndicadores> createState() => _PantallaIndicadoresState();
}

class _PantallaIndicadoresState extends State<PantallaIndicadores> {
  late final IndicadoresViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = IndicadoresViewModel(admin: context.read<AdminRepository>());
    _vm.cargar.ejecutar();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  /// "30 nov, 18:20" en la hora del equipo.
  static String _cuando(DateTime d) => '${Fechas.corta(d.toLocal())}, ${formatoHora(d)}';

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, limites) {
        final columnas = limites.maxWidth >= 1150 ? 3 : (limites.maxWidth >= 760 ? 2 : 1);
        return ListenableBuilder(
          listenable: Listenable.merge([_vm, _vm.cargar]),
          builder: (context, _) {
            final a = _vm.analitica;
            final encabezado = EncabezadoInterno(
              titulo: t.tituloIndicadores,
              subtitulo: t.indicadoresSubtitulo,
              respaldo: Rutas.admin,
            );
            if (a == null) {
              final error = _vm.cargar.error;
              return ListView(
                padding: const EdgeInsets.fromLTRB(KaizenMedidas.e32, 28, KaizenMedidas.e32, KaizenMedidas.e32),
                children: [
                  encabezado,
                  const SizedBox(height: KaizenMedidas.e24),
                  if (error == null)
                    const SizedBox(height: 200, child: EstadoCargando())
                  else
                    EstadoError(
                      mensaje: error.tipo == TipoError.analiticaNoDisponible
                          ? t.indicadoresNoDisponible
                          : mensajeDeError(error, t),
                      onReintentar: _vm.cargar.ejecutar,
                    ),
                ],
              );
            }
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1240),
                child: ListView(
                  key: const ValueKey('lista-indicadores'),
                  padding: const EdgeInsets.fromLTRB(KaizenMedidas.e32, 28, KaizenMedidas.e32, KaizenMedidas.e32),
                  children: [
                    encabezado,
                    const SizedBox(height: KaizenMedidas.e12),
                    _Meta(analitica: a, cuando: _cuando),
                    const SizedBox(height: KaizenMedidas.e16),
                    _SelectorVista(vista: _vm.vista, onCambio: _vm.elegirVista),
                    const SizedBox(height: KaizenMedidas.e16),
                    LayoutBuilder(
                      builder: (context, l) {
                        const espacio = KaizenMedidas.e16;
                        // Las PNG traen texto chico: a lo más dos por fila.
                        final n = _vm.vista == VistaGraficas.matplotlib && columnas > 2 ? 2 : columnas;
                        final ancho = (l.maxWidth - espacio * (n - 1)) / n;
                        return Wrap(
                          spacing: espacio,
                          runSpacing: espacio,
                          children: [
                            for (final i in _vm.indicadores)
                              SizedBox(
                                width: ancho,
                                child: _vm.vista == VistaGraficas.matplotlib
                                    ? _TarjetaMatplotlib(indicador: i, imagen: _vm.imagen(i.codigo))
                                    : _TarjetaIndicador(indicador: i),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Datos sintéticos, cuándo se calculó, la próxima corrida y la versión del ETL.
class _Meta extends StatelessWidget {
  const _Meta({required this.analitica, required this.cuando});

  final PanelAnalitica analitica;
  final String Function(DateTime) cuando;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final estilo = Theme.of(context).textTheme.labelMedium?.copyWith(color: KaizenColores.marino800);
    Widget pildora(String texto, {Key? key, Color fondo = KaizenColores.azul50}) => Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: KaizenMedidas.e12, vertical: 6),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(KaizenMedidas.radioCelda)),
      child: Text(texto, style: estilo),
    );
    final etl = analitica.etl;
    return Wrap(
      spacing: KaizenMedidas.e8,
      runSpacing: KaizenMedidas.e8,
      children: [
        if (analitica.datosSinteticos)
          pildora(t.indicadoresSinteticos, key: const ValueKey('pildora-sinteticos'), fondo: KaizenColores.avisoFondo),
        if (analitica.generadoEn case final g?) pildora(t.indicadoresGenerado(cuando(g))),
        if (analitica.proximaCorrida case final p?) pildora(t.indicadoresProxima(cuando(p))),
        if (etl?.version case final v?)
          pildora(t.indicadoresEtl(v, etl?.duracionS == null ? '—' : etl!.duracionS!.round().toString())),
      ],
    );
  }
}

class _TarjetaIndicador extends StatelessWidget {
  const _TarjetaIndicador({required this.indicador});

  final IndicadorAnalitica indicador;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final secundario = texto.bodySmall?.copyWith(color: KaizenColores.textoSecundario);
    final (desde, hasta) = (indicador.desde, indicador.hasta);
    return TarjetaKaizen(
      key: ValueKey('indicador-${indicador.codigo}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${indicador.codigo} · ${indicador.titulo}', style: texto.titleMedium),
          if (indicador.pregunta case final p?) ...[const SizedBox(height: 2), Text(p, style: secundario)],
          const SizedBox(height: KaizenMedidas.e12),
          GraficaIndicador(indicador: indicador),
          if (indicador.codigo == 'I5') ...[
            const SizedBox(height: KaizenMedidas.e8),
            Text(t.indicadoresAsociacion, style: secundario?.copyWith(fontStyle: FontStyle.italic)),
          ],
          if (indicador.nota case final n?) ...[const SizedBox(height: KaizenMedidas.e8), AvisoKaizen(texto: n)],
          if (desde != null && hasta != null) ...[
            const SizedBox(height: KaizenMedidas.e8),
            Text(
              desde == hasta ? Fechas.corta(hasta) : t.indicadoresPeriodo(Fechas.corta(desde), Fechas.corta(hasta)),
              style: secundario,
            ),
          ],
        ],
      ),
    );
  }
}

/// "Gráficas de la app | Matplotlib (servidor)".
class _SelectorVista extends StatelessWidget {
  const _SelectorVista({required this.vista, required this.onCambio});

  final VistaGraficas vista;
  final ValueChanged<VistaGraficas> onCambio;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Wrap(
      spacing: KaizenMedidas.e16,
      runSpacing: KaizenMedidas.e8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<VistaGraficas>(
          key: const ValueKey('selector-vista-graficas'),
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: VistaGraficas.app,
              icon: const Icon(Icons.insights_outlined, size: 18),
              label: Text(t.indicadoresVistaApp),
            ),
            ButtonSegment(
              value: VistaGraficas.matplotlib,
              icon: const Icon(Icons.image_outlined, size: 18),
              label: Text(t.indicadoresVistaMatplotlib),
            ),
          ],
          selected: {vista},
          onSelectionChanged: (s) => onCambio(s.first),
        ),
        if (vista == VistaGraficas.matplotlib)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              t.indicadoresVistaAyuda,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: KaizenColores.textoSecundario),
            ),
          ),
      ],
    );
  }
}

/// La PNG de Matplotlib del servidor (ya trae título, pregunta, ejes, fuente, periodo y "datos sintéticos").
/// Tocarla la abre en grande, con zoom.
class _TarjetaMatplotlib extends StatelessWidget {
  const _TarjetaMatplotlib({required this.indicador, required this.imagen});

  final IndicadorAnalitica indicador;
  final Future<Result<Uint8List>> imagen;

  void _ampliar(BuildContext context, Uint8List png) {
    final t = AppLocalizations.of(context);
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        key: ValueKey('ampliada-${indicador.codigo}'),
        insetPadding: const EdgeInsets.all(KaizenMedidas.e24),
        child: Stack(
          children: [
            InteractiveViewer(
              maxScale: 5,
              child: Image.memory(png, fit: BoxFit.contain, semanticLabel: '${indicador.codigo} · ${indicador.titulo}'),
            ),
            Positioned(
              top: KaizenMedidas.e8,
              right: KaizenMedidas.e8,
              child: IconButton.filledTonal(
                tooltip: t.cerrar,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    return TarjetaKaizen(
      key: ValueKey('matplotlib-${indicador.codigo}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${indicador.codigo} · ${indicador.titulo}', style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e12),
          FutureBuilder<Result<Uint8List>>(
            future: imagen,
            builder: (context, foto) => switch (foto.data) {
              Exito(valor: final png) => Semantics(
                button: true,
                label: t.indicadoresMatplotlibDescripcion(indicador.titulo),
                child: InkWell(
                  onTap: () => _ampliar(context, png),
                  borderRadius: BorderRadius.circular(KaizenMedidas.radioCelda),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ExcludeSemantics(child: Image.memory(png, fit: BoxFit.contain, gaplessPlayback: true)),
                      const SizedBox(height: KaizenMedidas.e4),
                      ExcludeSemantics(
                        child: Text(
                          t.indicadoresAmpliar,
                          textAlign: TextAlign.end,
                          style: texto.labelSmall?.copyWith(color: KaizenColores.textoSecundario),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Fallo(:final error) => Padding(
                padding: const EdgeInsets.symmetric(vertical: KaizenMedidas.e16),
                child: MensajeError(
                  error.tipo == TipoError.analiticaNoDisponible
                      ? t.indicadoresNoDisponible
                      : t.indicadoresMatplotlibError,
                ),
              ),
              null => const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
            },
          ),
        ],
      ),
    );
  }
}
