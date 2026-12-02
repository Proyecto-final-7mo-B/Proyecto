import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/habitos/habitos_repository.dart';
import '../../../data/repositories/progreso/progreso_repository.dart';
import '../../../domain/models/progreso.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/rutas.dart';
import '../../../utils/reloj.dart';
import '../../core/mensajes.dart';
import '../../core/tema/iconos.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/encabezado_pantalla.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/selector_segmentado.dart';
import '../../core/widgets/tarjeta_kpi.dart';
import '../../hoy/widgets/panel_hoy.dart';
import '../view_models/progreso_viewmodel.dart';
import 'grafica_cumplimiento.dart';
import 'rachas_categoria.dart';
import 'tarjetas_progreso.dart';

/// Progreso (Paso 15, bosquejo 05): semana, mes o año con el cumplimiento y su variación, los hábitos activos, la
/// línea de cumplimiento diario, las rachas por categoría, el crecimiento de las metas, la meta semanal de la OMS y
/// cada hábito con su zona según la evidencia.
///
/// En el teléfono va en una columna (2 indicadores arriba y **Mi semana**); en escritorio y web, 4 indicadores y la
/// gráfica junto a las rachas en columnas.
class PantallaProgreso extends StatefulWidget {
  const PantallaProgreso({super.key});

  static const double anchoEscritorio = 900;
  static const double anchoMaximo = 1200;

  @override
  State<PantallaProgreso> createState() => _PantallaProgresoState();
}

class _PantallaProgresoState extends State<PantallaProgreso> {
  late final ProgresoViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = ProgresoViewModel(
      progreso: context.read<ProgresoRepository>(),
      habitos: context.read<HabitosRepository>(),
      reloj: context.read<Reloj>(),
    );
    _vm.cargar.ejecutarConCopia();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, limites) {
        final ancho = limites.maxWidth >= PantallaProgreso.anchoEscritorio;
        return ListenableBuilder(
          listenable: Listenable.merge([_vm, _vm.cargar]),
          builder: (context, _) {
            final p = _vm.progreso;
            final List<Widget> cuerpo;
            if (_vm.cargar.error case final error? when p == null) {
              cuerpo = [EstadoError(mensaje: mensajeDeError(error, t), onReintentar: _vm.cargar.ejecutar)];
            } else if (_vm.errorPeriodo case final error?) {
              cuerpo = [EstadoError(mensaje: mensajeDeError(error, t), onReintentar: _vm.reintentarPeriodo)];
            } else if (p == null || _vm.cargandoPeriodo) {
              cuerpo = [const EstadoCargando()];
            } else {
              cuerpo = _contenido(context, p, ancho);
            }
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: PantallaProgreso.anchoMaximo),
                child: ListView(
                  padding: ancho
                      ? const EdgeInsets.fromLTRB(KaizenMedidas.e32, 28, KaizenMedidas.e32, KaizenMedidas.e32)
                      : const EdgeInsets.fromLTRB(
                          KaizenMedidas.e20,
                          KaizenMedidas.e24,
                          KaizenMedidas.e20,
                          KaizenMedidas.e32,
                        ),
                  children: [
                    EncabezadoPantalla(
                      titulo: t.tituloProgreso,
                      subtitulo: t.subtituloProgreso,
                      acciones: [
                        if (!ancho)
                          TextButton.icon(
                            key: const ValueKey('ir-mi-semana'),
                            onPressed: () => context.push(Rutas.miSemana),
                            icon: const Icon(Icons.date_range_outlined),
                            label: Text(t.tituloMiSemana),
                          ),
                      ],
                    ),
                    const SizedBox(height: KaizenMedidas.e16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: ancho ? 360 : double.infinity),
                        child: SelectorSegmentado<Periodo>(
                          opciones: [
                            (valor: Periodo.semana, etiqueta: t.progSemana),
                            (valor: Periodo.mes, etiqueta: t.progMes),
                            (valor: Periodo.anio, etiqueta: t.progAnio),
                          ],
                          seleccionado: _vm.periodo,
                          onCambio: _vm.elegirPeriodo,
                        ),
                      ),
                    ),
                    const SizedBox(height: KaizenMedidas.e16),
                    ...cuerpo,
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  List<Widget> _contenido(BuildContext context, Progreso p, bool ancho) {
    final t = AppLocalizations.of(context);
    final cumplimiento = TarjetaKpi(
      key: const ValueKey('kpi-cumplimiento'),
      valor: p.cumplimiento == null ? '—' : t.porcentaje(p.cumplimiento!.round()),
      etiqueta: t.progCumplimiento,
      variacion: p.variacion,
    );
    final activos = TarjetaKpi(
      key: const ValueKey('kpi-activos'),
      valor: '${p.habitosActivos}',
      etiqueta: t.progHabitosActivos,
    );
    final mejor = _vm.mejorRacha;
    final crec = p.crecimientoMetas;
    final grafica = GraficaCumplimiento(dias: p.porDia, periodo: p.periodo, alto: ancho ? 240 : 180);
    final rachas = RachasPorCategoria(rachas: p.mejoresRachas, columnas: ancho);
    final oms = p.actividadSemanal;
    final porHabito = TarjetaPorHabito(habitos: _vm.porHabito, titulo: t.progPorHabito);
    const separacion = SizedBox(height: KaizenMedidas.e16);
    if (!ancho) {
      return [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cumplimiento),
              const SizedBox(width: KaizenMedidas.e12),
              Expanded(child: activos),
            ],
          ),
        ),
        separacion,
        grafica,
        separacion,
        rachas,
        if (crec != null && crec != 0) ...[separacion, TarjetaCrecimiento(crecimiento: crec)],
        if (oms != null && p.periodo == Periodo.semana) ...[separacion, TarjetaMetaOms(actividad: oms)],
        separacion,
        porHabito,
      ];
    }
    return [
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: cumplimiento),
            const SizedBox(width: KaizenMedidas.e16),
            Expanded(child: activos),
            const SizedBox(width: KaizenMedidas.e16),
            Expanded(
              child: TarjetaKpi(
                key: const ValueKey('kpi-mejor-racha'),
                valor: mejor == null ? '—' : '${mejor.rachaMaxima}',
                etiqueta: t.progMejorRacha,
                icono: KaizenIconos.racha,
              ),
            ),
            const SizedBox(width: KaizenMedidas.e16),
            Expanded(
              child: TarjetaKpi(
                key: const ValueKey('kpi-crecimiento'),
                valor: crec == null ? '—' : TarjetaKpi.formatoVariacion(crec.roundToDouble()),
                etiqueta: t.progCrecimientoMetas,
              ),
            ),
          ],
        ),
      ),
      separacion,
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: grafica),
            const SizedBox(width: KaizenMedidas.e16),
            Expanded(child: rachas),
          ],
        ),
      ),
      separacion,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: porHabito),
          if (oms != null && p.periodo == Periodo.semana) ...[
            const SizedBox(width: KaizenMedidas.e16),
            Expanded(child: TarjetaMetaOms(actividad: oms)),
          ],
        ],
      ),
    ];
  }
}
