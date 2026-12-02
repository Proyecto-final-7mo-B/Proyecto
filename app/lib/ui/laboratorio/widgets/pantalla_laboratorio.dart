import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/cuenta/cuenta_repository.dart';
import '../../../data/repositories/laboratorio/laboratorio_repository.dart';
import '../../../data/repositories/senales/senales_repository.dart';
import '../../../data/services/api/errores_api.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/fechas.dart';
import '../../../utils/reloj.dart';
import '../../../utils/result.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/iconos.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/aviso_kaizen.dart';
import '../../core/widgets/dialogo_confirmacion.dart';
import '../../core/widgets/encabezado_pantalla.dart';
import '../../core/widgets/estados.dart';
import '../view_models/laboratorio_viewmodel.dart';
import 'grafica_senales.dart';
import 'tarjeta_perspectiva.dart';
import 'tarjeta_senal_dia.dart';

/// Laboratorio personal (Paso 13, bosquejo 07): señal de hoy, perspectivas de la semana, tendencia de 30 días y la
/// leyenda fija "asociaciones, no causas".
///
/// En el teléfono va todo en una columna; en escritorio y web, la señal y la tendencia a la izquierda y las
/// perspectivas en dos columnas a la derecha.
class PantallaLaboratorio extends StatefulWidget {
  const PantallaLaboratorio({super.key});

  static const double anchoEscritorio = 900;
  static const double anchoMaximo = 1200;

  @override
  State<PantallaLaboratorio> createState() => _PantallaLaboratorioState();
}

class _PantallaLaboratorioState extends State<PantallaLaboratorio> {
  late final LaboratorioViewModel _vm;
  bool _dialogoAbierto = false;

  @override
  void initState() {
    super.initState();
    _vm = LaboratorioViewModel(
      senales: context.read<SenalesRepository>(),
      laboratorio: context.read<LaboratorioRepository>(),
      cuenta: context.read<CuentaRepository>(),
      reloj: context.read<Reloj>(),
    )..addListener(_revisarConsentimiento);
    _vm.cargar.ejecutarConCopia();
  }

  @override
  void dispose() {
    _vm
      ..removeListener(_revisarConsentimiento)
      ..dispose();
    super.dispose();
  }

  void _avisar(String texto) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));

  /// El ViewModel pidió el consentimiento (403 o la cuenta no lo tiene): se abre el diálogo una vez.
  void _revisarConsentimiento() {
    if (_vm.pideConsentimiento && !_dialogoAbierto) {
      _vm.consentimientoAtendido();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _activar();
        }
      });
    }
  }

  Future<void> _activar() async {
    if (_dialogoAbierto) {
      return;
    }
    final t = AppLocalizations.of(context);
    _dialogoAbierto = true;
    final si = await DialogoConfirmacion.mostrar(
      context,
      titulo: t.labConsentimientoTitulo,
      mensaje: t.labConsentimientoMensaje,
      textoConfirmar: t.labConsentimientoActivar,
    );
    _dialogoAbierto = false;
    if (!si || !mounted) {
      return;
    }
    await _vm.activarSenales.ejecutar();
    if (!mounted) {
      return;
    }
    switch (_vm.activarSenales.resultado) {
      case Exito():
        _avisar(_vm.guardadaHoy ? t.labSenalGuardadaAviso : t.labConsentimientoActivado);
      case Fallo(:final error):
        _avisar(mensajeDeError(error, t));
      case null:
        break;
    }
  }

  Future<void> _guardar() async {
    await _vm.guardarSenal.ejecutar();
    if (!mounted) {
      return;
    }
    final t = AppLocalizations.of(context);
    switch (_vm.guardarSenal.resultado) {
      case Exito():
        _avisar(t.labSenalGuardadaAviso);
      case Fallo(:final error) when error.tipo != TipoError.consentimientoRequerido:
        _avisar(mensajeDeError(error, t));
      default:
        break; // El 403 abre el diálogo.
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, limites) {
        final ancho = limites.maxWidth >= PantallaLaboratorio.anchoEscritorio;
        return ListenableBuilder(
          listenable: Listenable.merge([_vm, _vm.cargar, _vm.guardarSenal, _vm.activarSenales]),
          builder: (context, _) {
            final List<Widget> senal;
            if (_vm.cargar.error case final error? when !_vm.cargado) {
              senal = [EstadoError(mensaje: mensajeDeError(error, t), onReintentar: _vm.cargar.ejecutar)];
            } else if (!_vm.cargado) {
              senal = [const EstadoCargando()];
            } else {
              senal = [
                TarjetaSenalDia(vm: _vm, onGuardar: _guardar, onActivar: _activar),
                if (_vm.consiente != false) ...[
                  const SizedBox(height: KaizenMedidas.e16),
                  GraficaSenales(
                    senales: _vm.recientes,
                    hasta: _vm.hoy,
                    dias: LaboratorioViewModel.diasTendencia,
                    promedioAnimo: _vm.promedioAnimo,
                    promedioEnergia: _vm.promedioEnergia,
                    alto: ancho ? 220 : 180,
                  ),
                ],
              ];
            }
            final perspectivas = _SeccionPerspectivas(vm: _vm, dosColumnas: ancho);
            final leyenda = Padding(
              padding: const EdgeInsets.only(top: KaizenMedidas.e16),
              child: Text(
                t.labLeyenda,
                key: const ValueKey('leyenda-laboratorio'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            );
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: PantallaLaboratorio.anchoMaximo),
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
                    EncabezadoPantalla(titulo: t.tituloLaboratorio, subtitulo: t.subtituloLaboratorio),
                    const SizedBox(height: KaizenMedidas.e16),
                    if (ancho)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: senal),
                          ),
                          const SizedBox(width: KaizenMedidas.e16),
                          Expanded(flex: 3, child: perspectivas),
                        ],
                      )
                    else ...[
                      // Teléfono (bosquejo móvil 07): la señal, lo que notamos y después la tendencia.
                      senal.first,
                      const SizedBox(height: KaizenMedidas.e20),
                      perspectivas,
                      ...senal.skip(1),
                    ],
                    leyenda,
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

/// "Esta semana notamos": la semana (con ‹ ›), el aviso de copia guardada, los estados y las tarjetas.
class _SeccionPerspectivas extends StatelessWidget {
  const _SeccionPerspectivas({required this.vm, required this.dosColumnas});

  final LaboratorioViewModel vm;
  final bool dosColumnas;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final p = vm.perspectivas;
    final rango = vm.rangoSemana;
    Widget cuerpo;
    if (vm.errorPerspectivas case final error?) {
      cuerpo = EstadoError(mensaje: mensajeDeError(error, t), onReintentar: vm.reintentarPerspectivas);
    } else if (p == null || (vm.cargandoPerspectivas && p.semana != vm.semana)) {
      cuerpo = const EstadoCargando();
    } else if (!p.datosSuficientes) {
      cuerpo = EstadoVacio(
        key: const ValueKey('datos-insuficientes'),
        icono: KaizenIconos.laboratorio,
        titulo: t.labDatosInsuficientes,
        mensaje: t.labDatosInsuficientesDetalle,
      );
    } else if (p.perspectivas.isEmpty) {
      cuerpo = EstadoVacio(
        icono: KaizenIconos.laboratorio,
        titulo: t.labSinPerspectivas,
        mensaje: t.labSinPerspectivasDetalle,
      );
    } else {
      final tarjetas = [for (final x in p.perspectivas) TarjetaPerspectiva(perspectiva: x)];
      cuerpo = dosColumnas
          // De dos en dos, con la misma altura en cada renglón (como en el bosquejo de escritorio).
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < tarjetas.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: KaizenMedidas.e12),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: tarjetas[i]),
                        const SizedBox(width: KaizenMedidas.e12),
                        Expanded(child: i + 1 < tarjetas.length ? tarjetas[i + 1] : const SizedBox.shrink()),
                      ],
                    ),
                  ),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, x) in tarjetas.indexed) ...[if (i > 0) const SizedBox(height: KaizenMedidas.e12), x],
              ],
            );
    }
    final generado = p?.generadoEn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(header: true, child: Text(t.labEstaSemana, style: texto.titleMedium)),
            ),
            IconButton(
              key: const ValueKey('semana-anterior'),
              tooltip: t.labSemanaAnterior,
              onPressed: vm.puedeIrAtras && !vm.cargandoPerspectivas ? vm.semanaAnterior : null,
              icon: const Icon(KaizenIconos.atras),
            ),
            IconButton(
              key: const ValueKey('semana-siguiente'),
              tooltip: t.labSemanaSiguiente,
              onPressed: vm.puedeIrAdelante && !vm.cargandoPerspectivas ? vm.semanaSiguiente : null,
              icon: const Icon(KaizenIconos.siguiente),
            ),
          ],
        ),
        Text(
          t.labSemanaDe(Fechas.corta(rango.desde), Fechas.corta(rango.hasta)),
          key: const ValueKey('semana-laboratorio'),
          style: texto.bodySmall!.copyWith(color: KaizenColores.textoSecundario),
        ),
        const SizedBox(height: KaizenMedidas.e12),
        if (vm.desdeCopia) ...[
          AvisoKaizen(
            key: const ValueKey('copia-guardada'),
            texto: t.labCopiaGuardada,
            icono: KaizenIconos.sinConexion,
          ),
          const SizedBox(height: KaizenMedidas.e12),
        ],
        cuerpo,
        if (generado != null && vm.errorPerspectivas == null && (p?.datosSuficientes ?? false)) ...[
          const SizedBox(height: KaizenMedidas.e8),
          Text(t.labGeneradoEn(Fechas.larga(generado.toLocal())), style: texto.bodySmall),
        ],
      ],
    );
  }
}
