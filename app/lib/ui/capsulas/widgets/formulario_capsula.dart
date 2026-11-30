import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../config/constantes.dart';
import '../../../data/services/fotos/servicio_fotos.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/iconos.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/anillo_progreso.dart';
import '../../core/widgets/aviso_kaizen.dart';
import '../../core/widgets/chips_seleccion.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../view_models/capsulas_viewmodel.dart';

/// "Nueva cápsula": hábito, mensaje (con contador de **bytes**), foto (solo en el teléfono), objetivo y "Sellar".
class FormularioCapsula extends StatelessWidget {
  const FormularioCapsula({
    required this.vm,
    required this.controlador,
    required this.conTarjetaHabito,
    required this.onSellar,
    required this.onFoto,
    super.key,
  });

  final CapsulasViewModel vm;
  final TextEditingController controlador;

  /// En el teléfono, la tarjeta azul del hábito va arriba (bosquejo móvil 08).
  final bool conTarjetaHabito;
  final VoidCallback onSellar;
  final ValueChanged<FuenteFoto> onFoto;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    if (vm.habitoNoEncontrado) {
      return EstadoVacio(icono: KaizenIconos.capsulas, titulo: t.capHabitoNoEncontrado);
    }
    if (vm.habitos.isEmpty) {
      return EstadoVacio(
        key: const ValueKey('capsula-sin-habitos'),
        icono: KaizenIconos.capsulas,
        titulo: t.capSinHabitos,
        mensaje: t.capSinHabitosDetalle,
      );
    }
    final error = vm.errorMensaje;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (conTarjetaHabito) ...[
          _TarjetaHabito(vm: vm),
          const SizedBox(height: KaizenMedidas.e20),
        ] else ...[
          Semantics(header: true, child: Text(t.tituloNuevaCapsula, style: texto.titleMedium)),
          const SizedBox(height: KaizenMedidas.e12),
        ],
        if (!vm.fotosDisponibles) ...[
          AvisoKaizen(key: const ValueKey('aviso-foto-telefono'), texto: t.capFotoSoloTelefono),
          const SizedBox(height: KaizenMedidas.e16),
        ],
        if (vm.habitoFijo == null && vm.habitos.length > 1) ...[
          Text(t.capElegirHabito, style: texto.titleSmall),
          const SizedBox(height: KaizenMedidas.e8),
          ChipsSeleccion<String>(
            opciones: [for (final h in vm.habitos) (valor: h.id, etiqueta: h.nombre)],
            seleccionados: {?vm.habito?.id},
            onCambio: vm.sellar.ejecutando ? null : (s) => s.isEmpty ? null : vm.elegirHabito(s.first),
          ),
          const SizedBox(height: KaizenMedidas.e16),
        ],
        Text(t.capTuMensaje, style: texto.titleSmall),
        const SizedBox(height: KaizenMedidas.e8),
        TextField(
          key: const ValueKey('mensaje-capsula'),
          controller: controlador,
          enabled: !vm.sellar.ejecutando,
          minLines: 3,
          maxLines: 6,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          // 500 caracteres como los cuenta una persona (un emoji es uno); al pegar un texto más largo se recorta.
          maxLength: Limites.mensajeCapsulaMaxCaracteres,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          onChanged: (v) => vm.mensaje = v,
          decoration: InputDecoration(
            hintText: t.capMensajePista,
            errorText: error == null ? null : mensajeValidacion(error, t),
            counterText: t.capCaracteres(vm.caracteresMensaje, vm.maximoCaracteres),
          ),
        ),
        if (vm.fotosDisponibles) ...[const SizedBox(height: KaizenMedidas.e12), _Foto(vm: vm, onFoto: onFoto)],
        const SizedBox(height: KaizenMedidas.e16),
        Text(t.capSeAbreAl, style: texto.titleSmall),
        const SizedBox(height: KaizenMedidas.e8),
        ChipsSeleccion<int>(
          opciones: [for (final d in Limites.rachasObjetivo) (valor: d, etiqueta: t.nDias(d))],
          seleccionados: {vm.objetivo},
          onCambio: vm.sellar.ejecutando ? null : (s) => s.isEmpty ? null : vm.elegirObjetivo(s.first),
        ),
        const SizedBox(height: KaizenMedidas.e8),
        Text(t.capCuentaDesdeHoy, style: texto.bodySmall),
        const SizedBox(height: KaizenMedidas.e16),
        FilledButton.icon(
          key: const ValueKey('sellar-capsula'),
          onPressed: vm.puedeSellar ? onSellar : null,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(KaizenMedidas.altoBoton)),
          icon: vm.sellar.ejecutando
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(KaizenIconos.candado),
          label: Text(t.capSellar),
        ),
      ],
    );
  }
}

/// Tarjeta azul del hábito elegido: anillo (vacío: la racha de la cápsula empieza al sellarla), nombre, racha
/// actual y el objetivo.
class _TarjetaHabito extends StatelessWidget {
  const _TarjetaHabito({required this.vm});

  final CapsulasViewModel vm;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final h = vm.habito!;
    return TarjetaKaizen(
      key: const ValueKey('tarjeta-habito-capsula'),
      estilo: EstiloTarjeta.destacada,
      relleno: const EdgeInsets.all(KaizenMedidas.e20),
      child: Row(
        children: [
          AnilloProgreso(
            valor: 0,
            lado: 76,
            grosor: 8,
            colorPista: KaizenColores.marino700,
            etiquetaSemantica: t.capProgreso(0, vm.objetivo),
            child: const Icon(KaizenIconos.capsulaSellada, color: KaizenColores.superficie),
          ),
          const SizedBox(width: KaizenMedidas.e16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: texto.titleLarge!.copyWith(color: KaizenColores.superficie),
                ),
                const SizedBox(height: KaizenMedidas.e4),
                Text(
                  t.capRachaActual(t.nDias(h.racha.actual)),
                  style: texto.bodyMedium!.copyWith(color: KaizenColores.textoSobreMarino),
                ),
                Text(t.capSeAbreEn(vm.objetivo), style: texto.labelLarge!.copyWith(color: KaizenColores.superficie)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Cámara" y "Galería", o la miniatura de la foto elegida con "Quitar foto".
class _Foto extends StatelessWidget {
  const _Foto({required this.vm, required this.onFoto});

  final CapsulasViewModel vm;
  final ValueChanged<FuenteFoto> onFoto;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final bytes = vm.vistaFoto;
    final ocupado = vm.sellar.ejecutando;
    final botones = Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const ValueKey('foto-camara'),
            onPressed: ocupado ? null : () => onFoto(FuenteFoto.camara),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(t.capCamara),
          ),
        ),
        const SizedBox(width: KaizenMedidas.e12),
        Expanded(
          child: OutlinedButton.icon(
            key: const ValueKey('foto-galeria'),
            onPressed: ocupado ? null : () => onFoto(FuenteFoto.galeria),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: const Icon(Icons.image_outlined),
            label: Text(t.capGaleria),
          ),
        ),
      ],
    );
    if (bytes == null) {
      return botones;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: KaizenMedidas.bordeControl,
              child: Image.memory(
                bytes,
                key: const ValueKey('miniatura-foto'),
                width: 72,
                height: 72,
                fit: BoxFit.cover,
                semanticLabel: t.capFotoDeCapsula,
                errorBuilder: (_, _, _) => const SizedBox.square(dimension: 72, child: Icon(Icons.image_outlined)),
              ),
            ),
            const SizedBox(width: KaizenMedidas.e12),
            Expanded(child: Text(t.capFotoAgregada, style: Theme.of(context).textTheme.bodySmall)),
            TextButton(
              key: const ValueKey('quitar-foto'),
              onPressed: ocupado ? null : vm.quitarFoto,
              child: Text(t.capQuitarFoto),
            ),
          ],
        ),
        const SizedBox(height: KaizenMedidas.e8),
        botones,
      ],
    );
  }
}
