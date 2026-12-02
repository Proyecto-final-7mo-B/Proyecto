import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/escalera/escalera_repository.dart';
import '../../../data/repositories/habitos/habitos_repository.dart';
import '../../../domain/models/escalera.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/rutas.dart';
import '../../../utils/fechas.dart';
import '../../../utils/reloj.dart';
import '../../core/formatos.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/iconos.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/boton_volver.dart';
import '../../core/widgets/encabezado_pantalla.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/icono_escalera.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../../hoy/widgets/tarjetas_hoy.dart';
import '../view_models/escalera_viewmodel.dart';
import 'dibujo_escalera.dart';

/// Escalera Kaizen (Paso 12, bosquejo 06).
///
/// - `/escalera` (sección del riel y de la barra superior): se elige el hábito; primero los que tienen un micro-paso.
/// - `/habitos/:id/escalera` ("Ver escalera" del detalle): la de ese hábito, con regresar.
///
/// Muestra la escalera con "Aquí vas", hasta 2 niveles proyectados y la banda de lo recomendado; el micro-paso con su
/// motivo (Aceptar / Mantener) o lo que dice la Escalera (ritmo ideal, arriba de lo recomendado, apagada…); "Cómo se
/// decide" y el historial. Sin fuentes (regla del 27-nov): "¿En qué nos basamos?" abre Acerca de Kaizen.
class PantallaEscalera extends StatefulWidget {
  const PantallaEscalera({this.habitoId, super.key});

  final String? habitoId;

  static const double anchoEscritorio = 900;
  static const double anchoMaximo = 1200;

  @override
  State<PantallaEscalera> createState() => _PantallaEscaleraState();
}

class _PantallaEscaleraState extends State<PantallaEscalera> {
  late final EscaleraViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = EscaleraViewModel(
      habitos: context.read<HabitosRepository>(),
      escalera: context.read<EscaleraRepository>(),
      habitoFijo: widget.habitoId,
      reloj: context.read<Reloj>(),
    );
    _vm.cargar.ejecutarConCopia();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _responder(bool aceptar) async {
    final tipo = _vm.pendiente?.tipo;
    final unidad = _vm.escalera?.unidad ?? '';
    await _vm.responder.ejecutar(aceptar);
    if (!mounted) {
      return;
    }
    final t = AppLocalizations.of(context);
    final r = _vm.responder.resultado;
    final texto = switch (r?.valorONulo) {
      RespuestaSugerencia(:final nivel?, :final metaNueva?) when tipo == TipoSugerencia.bajar => t.escaleraMetaBajada(
        nivel,
        numero(metaNueva),
        unidad,
      ),
      RespuestaSugerencia(:final nivel?, :final metaNueva?) => t.metaAceptada(nivel, numero(metaNueva), unidad),
      RespuestaSugerencia() => t.metaMantenida,
      null => r?.errorONulo == null ? null : mensajeDeError(r!.errorONulo!, t),
    };
    if (texto != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(texto)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, limites) {
        final ancho = limites.maxWidth >= PantallaEscalera.anchoEscritorio;
        return ListenableBuilder(
          listenable: Listenable.merge([_vm, _vm.cargar, _vm.responder]),
          builder: (context, _) {
            final h = _vm.habito;
            final e = _vm.escalera;
            Widget cuerpo;
            if (_vm.cargar.error case final error? when !_vm.cargada) {
              cuerpo = EstadoError(mensaje: mensajeDeError(error, t), onReintentar: _vm.cargar.ejecutar);
            } else if (_vm.sinHabitos) {
              cuerpo = EstadoVacio(
                titulo: t.escaleraSinHabitos,
                accion: FilledButton(onPressed: () => context.push(Rutas.nuevoHabito), child: Text(t.nuevoHabito)),
              );
            } else if (h == null || e == null) {
              cuerpo = const EstadoCargando();
            } else {
              final dibujo = _TarjetaDibujo(vm: _vm, alto: ancho ? 340 : 240);
              final lateral = [
                _TarjetaMicroPaso(vm: _vm, ocupado: _vm.responder.ejecutando, onResponder: _responder),
                const SizedBox(height: KaizenMedidas.e12),
                const _ComoSeDecide(),
              ];
              cuerpo = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (ancho)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 3, child: dibujo),
                          const SizedBox(width: KaizenMedidas.e16),
                          Expanded(
                            flex: 2,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: lateral),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    dibujo,
                    const SizedBox(height: KaizenMedidas.e12),
                    ...lateral,
                  ],
                  const SizedBox(height: KaizenMedidas.e16),
                  _TarjetaHistorial(vm: _vm),
                ],
              );
            }
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: PantallaEscalera.anchoMaximo),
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
                    if (ancho && widget.habitoId == null)
                      EncabezadoPantalla(titulo: t.tituloEscalera, subtitulo: t.subtituloEscalera)
                    else
                      EncabezadoInterno(
                        titulo: t.tituloEscalera,
                        subtitulo: h == null || e == null
                            ? t.subtituloEscalera
                            : t.escaleraNivelDe(h.nombre, e.nivelActual, _vm.totalNiveles),
                        respaldo: widget.habitoId == null ? Rutas.hoy : Rutas.habito(widget.habitoId!),
                      ),
                    const SizedBox(height: KaizenMedidas.e16),
                    if (widget.habitoId == null && _vm.habitos.length > 1) ...[
                      _SelectorHabito(vm: _vm),
                      const SizedBox(height: KaizenMedidas.e16),
                    ],
                    cuerpo,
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

/// Los hábitos activos como chips; los que tienen micro-paso llevan la escalera.
class _SelectorHabito extends StatelessWidget {
  const _SelectorHabito({required this.vm});

  final EscaleraViewModel vm;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Semantics(
      label: t.escaleraElegirHabito,
      child: Wrap(
        spacing: KaizenMedidas.e8,
        runSpacing: KaizenMedidas.e8,
        children: [
          for (final h in vm.habitos)
            ChoiceChip(
              key: ValueKey('elegir-${h.id}'),
              label: Text(h.nombre),
              avatar: vm.tienePendiente(h.id)
                  ? IconoEscalera(
                      tamano: 16,
                      color: vm.habito?.id == h.id ? KaizenColores.superficie : KaizenColores.texto,
                    )
                  : null,
              tooltip: vm.tienePendiente(h.id) ? t.escaleraConMicroPaso : null,
              selected: vm.habito?.id == h.id,
              onSelected: (_) => vm.elegir(h.id),
            ),
        ],
      ),
    );
  }
}

class _TarjetaDibujo extends StatelessWidget {
  const _TarjetaDibujo({required this.vm, required this.alto});

  final EscaleraViewModel vm;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final e = vm.escalera!;
    return TarjetaKaizen(
      relleno: const EdgeInsets.all(KaizenMedidas.e20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.escaleraNivelDe(vm.habito!.nombre, e.nivelActual, vm.totalNiveles), style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e16),
          DibujoEscalera(escalones: vm.escalones, unidad: e.unidad, banda: vm.banda, alto: alto),
          if (vm.banda case final b?) ...[
            const SizedBox(height: KaizenMedidas.e12),
            Text(
              switch (vm.situacion) {
                SituacionEscalera.ritmoIdeal => t.escaleraBandaOptimo(numero(b.desde), numero(b.hasta), e.unidad),
                SituacionEscalera.arriba ||
                SituacionEscalera.excesiva ||
                SituacionEscalera.reduciendo => t.escaleraBandaArriba(numero(b.desde), numero(b.hasta), e.unidad),
                _ => t.escaleraBandaBajo(numero(b.desde), numero(b.hasta), e.unidad),
              },
              key: const ValueKey('explicacion-banda'),
              style: texto.bodyMedium,
            ),
          ],
          if (vm.proyectados.isNotEmpty) ...[
            const SizedBox(height: KaizenMedidas.e8),
            Text(t.escaleraLeyenda, style: texto.bodySmall),
          ],
        ],
      ),
    );
  }
}

/// El micro-paso pendiente con su motivo y Aceptar / Mantener; si no hay, lo que dice la Escalera.
class _TarjetaMicroPaso extends StatelessWidget {
  const _TarjetaMicroPaso({required this.vm, required this.ocupado, required this.onResponder});

  final EscaleraViewModel vm;
  final bool ocupado;
  final ValueChanged<bool> onResponder;

  static String motivo(SugerenciaPendiente s, AppLocalizations t) {
    final pct = s.cumplimiento14d?.round().toString();
    return switch (s.motivo) {
      MotivoSugerencia.excedeMaximo => t.escaleraMotivoExceso,
      _ when pct == null => t.escaleraMotivoExceso,
      MotivoSugerencia.cumplimientoAlto => t.escaleraMotivoAlto(pct),
      MotivoSugerencia.cumplimientoBajo => t.escaleraMotivoBajo(pct),
      MotivoSugerencia.cumplimiento => t.escaleraMotivoCumplimiento(pct),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final e = vm.escalera!;
    final s = vm.pendiente;
    if (s != null) {
      return TarjetaKaizen(
        key: const ValueKey('micro-paso'),
        estilo: EstiloTarjeta.suave,
        relleno: const EdgeInsets.all(KaizenMedidas.e20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconoEscalera(tamano: 22, color: KaizenColores.texto),
                const SizedBox(width: KaizenMedidas.e12),
                Flexible(child: Text(t.microPasoSugerido, style: texto.titleMedium)),
              ],
            ),
            const SizedBox(height: KaizenMedidas.e12),
            Text(motivo(s, t), style: texto.bodyMedium),
            const SizedBox(height: KaizenMedidas.e8),
            Text('${numero(e.metaActual)} → ${numero(s.metaPropuesta)} ${e.unidad}', style: texto.headlineSmall),
            const SizedBox(height: KaizenMedidas.e16),
            BotonesSugerencia(ocupado: ocupado, onResponder: onResponder),
          ],
        ),
      );
    }
    final (icono, color, titulo, detalle) = switch (vm.situacion) {
      SituacionEscalera.apagada => (
        Icons.pause_circle_outline,
        KaizenColores.textoSecundario,
        t.escaleraApagada,
        t.escaleraEncender,
      ),
      SituacionEscalera.ritmoIdeal => (
        Icons.verified_outlined,
        KaizenColores.verdeProgreso,
        t.escaleraRitmoIdeal,
        t.escaleraRitmoIdealDetalle,
      ),
      SituacionEscalera.arriba => (
        Icons.info_outline,
        KaizenColores.avisoTexto,
        t.escaleraArriba,
        t.escaleraSinSugerencia,
      ),
      SituacionEscalera.excesiva => (
        Icons.info_outline,
        KaizenColores.avisoTexto,
        t.escaleraExcesiva,
        t.escaleraSinSugerencia,
      ),
      SituacionEscalera.reduciendo => (
        KaizenIconos.cumplimiento,
        KaizenColores.tealBienestar,
        t.escaleraReduciendo,
        t.escaleraSinSugerencia,
      ),
      SituacionEscalera.sinReferencia => (
        KaizenIconos.cumplimiento,
        KaizenColores.tealBienestar,
        t.escaleraSinReferencia,
        t.escaleraSinSugerencia,
      ),
      SituacionEscalera.subiendo => (
        KaizenIconos.cumplimiento,
        KaizenColores.tealBienestar,
        t.escaleraSinSugerencia,
        null,
      ),
    }; // fmt: skip
    return TarjetaKaizen(
      key: ValueKey('situacion-${vm.situacion.name}'),
      relleno: const EdgeInsets.all(KaizenMedidas.e20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icono, color: color),
              const SizedBox(width: KaizenMedidas.e12),
              Expanded(child: Text(titulo, style: texto.titleSmall)),
            ],
          ),
          if (detalle != null) ...[const SizedBox(height: KaizenMedidas.e8), Text(detalle, style: texto.bodyMedium)],
          if (vm.situacion == SituacionEscalera.apagada) ...[
            const SizedBox(height: KaizenMedidas.e12),
            OutlinedButton.icon(
              onPressed: () => context.push(Rutas.editarHabito(vm.habito!.id)),
              icon: const Icon(KaizenIconos.editar),
              label: Text(t.escaleraEditar),
            ),
          ],
        ],
      ),
    );
  }
}

/// Las reglas de la Escalera v2 en palabras simples (doc. 02), sin fuentes.
class _ComoSeDecide extends StatelessWidget {
  const _ComoSeDecide();

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    return TarjetaKaizen(
      relleno: const EdgeInsets.all(KaizenMedidas.e20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.escaleraComoSeDecide, style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e8),
          for (final r in [t.escaleraRegla1, t.escaleraRegla2, t.escaleraRegla3, t.escaleraRegla4])
            Padding(
              padding: const EdgeInsets.only(bottom: KaizenMedidas.e8),
              child: Text(r, style: texto.bodyMedium),
            ),
          Text(t.escaleraTuDecides, style: texto.labelLarge!.copyWith(color: KaizenColores.azul600)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => context.push(Rutas.acerca),
              child: Text(t.enQueNosBasamos),
            ),
          ),
        ],
      ),
    );
  }
}

class _TarjetaHistorial extends StatelessWidget {
  const _TarjetaHistorial({required this.vm});

  final EscaleraViewModel vm;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final unidad = vm.escalera!.unidad;
    final inicio = vm.inicio;
    final cambios = vm.historial;
    return TarjetaKaizen(
      relleno: const EdgeInsets.all(KaizenMedidas.e20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.escaleraHistorial, style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e12),
          if (cambios.isEmpty && inicio == null) Text(t.escaleraSinHistorial, style: texto.bodyMedium),
          for (final c in cambios)
            _Renglon(
              texto:
                  '${t.escaleraCambio(Fechas.corta(c.fecha), numero(c.de), numero(c.a), unidad)} · '
                  '${switch (c.motivo) {
                    MotivoSugerencia.excedeMaximo => t.escaleraPorExceso,
                    MotivoSugerencia.cumplimientoBajo => t.escaleraParaRetomar,
                    _ => t.escaleraPorConstancia,
                  }}',
              estado: switch (c.estado) {
                EstadoSugerencia.aceptada => t.escaleraAceptado,
                EstadoSugerencia.rechazada => t.escaleraMantenido,
                _ => t.escaleraExpirado,
              },
              aceptado: c.estado == EstadoSugerencia.aceptada,
            ),
          if (inicio != null) _Renglon(texto: t.escaleraCreado(Fechas.corta(inicio))),
        ],
      ),
    );
  }
}

class _Renglon extends StatelessWidget {
  const _Renglon({required this.texto, this.estado, this.aceptado = false});

  final String texto;
  final String? estado;
  final bool aceptado;

  @override
  Widget build(BuildContext context) {
    final estilo = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KaizenMedidas.e8),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(color: KaizenColores.azul600, shape: BoxShape.circle),
          ),
          const SizedBox(width: KaizenMedidas.e12),
          Expanded(
            child: Text(texto, style: estilo.bodyMedium!.copyWith(fontWeight: FontWeight.w600)),
          ),
          if (estado != null)
            Text(
              estado!,
              style: estilo.labelLarge!.copyWith(
                color: aceptado ? KaizenColores.azul600 : KaizenColores.textoSecundario,
              ),
            ),
        ],
      ),
    );
  }
}
