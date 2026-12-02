import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/habitos/habitos_repository.dart';
import '../../../data/repositories/progreso/progreso_repository.dart';
import '../../../domain/models/progreso.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/rutas.dart';
import '../../../utils/fechas.dart';
import '../../../utils/reloj.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/anillo_progreso.dart';
import '../../core/widgets/boton_volver.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../../core/widgets/tarjeta_kpi.dart';
import '../../hoy/widgets/panel_hoy.dart';
import '../view_models/progreso_viewmodel.dart';
import 'grafica_cumplimiento.dart';
import 'tarjetas_progreso.dart';

/// "Mi semana" (Paso 15, bosquejo móvil 09): la semana de lunes a domingo con su calificación, la variación contra la
/// anterior y la mejor racha; el cumplimiento de cada día, la meta semanal de la OMS y cada hábito con su zona.
class PantallaMiSemana extends StatefulWidget {
  const PantallaMiSemana({super.key});

  @override
  State<PantallaMiSemana> createState() => _PantallaMiSemanaState();
}

class _PantallaMiSemanaState extends State<PantallaMiSemana> {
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
    return ListenableBuilder(
      listenable: Listenable.merge([_vm, _vm.cargar]),
      builder: (context, _) {
        final p = _vm.progreso;
        final lunes = Fechas.inicioSemana(_vm.hoy);
        final domingo = lunes.add(const Duration(days: 6));
        final List<Widget> cuerpo;
        if (_vm.cargar.error case final error?) {
          cuerpo = [EstadoError(mensaje: mensajeDeError(error, t), onReintentar: _vm.cargar.ejecutar)];
        } else if (p == null) {
          cuerpo = [const EstadoCargando()];
        } else {
          cuerpo = [
            _Resumen(vm: _vm, progreso: p),
            const SizedBox(height: KaizenMedidas.e16),
            GraficaCumplimiento(dias: p.porDia, periodo: Periodo.semana),
            if (p.actividadSemanal case final oms?) ...[
              const SizedBox(height: KaizenMedidas.e16),
              TarjetaMetaOms(actividad: oms),
            ],
            const SizedBox(height: KaizenMedidas.e16),
            TarjetaPorHabito(habitos: _vm.porHabito, titulo: t.progPorHabitoSemana),
          ];
        }
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                KaizenMedidas.e20,
                KaizenMedidas.e24,
                KaizenMedidas.e20,
                KaizenMedidas.e32,
              ),
              children: [
                EncabezadoInterno(
                  titulo: t.tituloMiSemana,
                  subtitulo: t.progSemanaDel(
                    Fechas.diaYMes(lunes.day, lunes.month),
                    Fechas.diaYMes(domingo.day, domingo.month),
                  ),
                  respaldo: Rutas.progreso,
                ),
                const SizedBox(height: KaizenMedidas.e16),
                ...cuerpo,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// La tarjeta azul de arriba: anillo con el %, la calificación, la variación y la mejor racha.
class _Resumen extends StatelessWidget {
  const _Resumen({required this.vm, required this.progreso});

  final ProgresoViewModel vm;
  final Progreso progreso;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final c = progreso.cumplimiento;
    final calificacion = switch (vm.calificacion) {
      CalificacionSemana.solida => t.progSemanaSolida,
      CalificacionSemana.buenRitmo => t.progSemanaBuenRitmo,
      CalificacionSemana.retomar => t.progSemanaRetomar,
      CalificacionSemana.sinDatos => t.progSemanaSinDatos,
    };
    final v = progreso.variacion;
    final mejor = vm.habitoConMejorRacha;
    return TarjetaKaizen(
      key: const ValueKey('resumen-semana'),
      estilo: EstiloTarjeta.destacada,
      relleno: const EdgeInsets.all(KaizenMedidas.e20),
      child: Row(
        children: [
          AnilloProgreso(
            valor: (c ?? 0) / 100,
            lado: 96,
            grosor: 9,
            color: KaizenColores.superficie,
            colorPista: KaizenColores.marino700,
            etiquetaSemantica: c == null ? t.progSinDatos : t.porcentaje(c.round()),
            child: Text(
              c == null ? '—' : t.porcentaje(c.round()),
              style: texto.titleMedium!.copyWith(color: KaizenColores.superficie),
            ),
          ),
          const SizedBox(width: KaizenMedidas.e16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(calificacion, style: texto.titleLarge!.copyWith(color: KaizenColores.superficie)),
                if (v != null)
                  Text(
                    t.progVsAnterior(TarjetaKpi.formatoVariacion(v.roundToDouble())),
                    style: texto.bodyMedium!.copyWith(color: KaizenColores.textoSobreMarino),
                  ),
                if (mejor != null && mejor.racha.actual > 0)
                  Text(
                    t.progMejorRachaDe(mejor.nombre, mejor.racha.actual),
                    style: texto.bodyMedium!.copyWith(color: KaizenColores.textoSobreMarino),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
