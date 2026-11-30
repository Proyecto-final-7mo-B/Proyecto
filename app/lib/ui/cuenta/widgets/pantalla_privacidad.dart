import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/cuenta/cuenta_repository.dart';
import '../../../data/services/exportar/servicio_exportar.dart';
import '../../../data/services/servicio_sesion.dart';
import '../../../domain/models/usuario.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/rutas.dart';
import '../../../utils/fechas.dart';
import '../../../utils/result.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/boton_volver.dart';
import '../../core/widgets/dialogo_confirmacion.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../view_models/privacidad_viewmodel.dart';
import 'dialogo_eliminar_cuenta.dart';

/// `/perfil/privacidad` (Paso 16): el aviso de privacidad y cómo ejercer cada derecho ARCO desde la app (LFPDPPP):
/// descargar los datos (acceso), corregir el nombre (rectificación), eliminar la cuenta (cancelación) y retirar el
/// consentimiento de la señal del día (oposición).
class PantallaPrivacidad extends StatefulWidget {
  const PantallaPrivacidad({super.key});

  static const double anchoMaximo = 760;

  @override
  State<PantallaPrivacidad> createState() => _PantallaPrivacidadState();
}

class _PantallaPrivacidadState extends State<PantallaPrivacidad> {
  late final PrivacidadViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = PrivacidadViewModel(cuenta: context.read<CuentaRepository>(), exportador: context.read<ServicioExportar>());
    _vm.cargar.ejecutar();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _avisar(String texto) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _descargar() async {
    final t = AppLocalizations.of(context);
    await _vm.exportar.ejecutar();
    if (!mounted) {
      return;
    }
    switch (_vm.exportar.resultado) {
      case Exito(valor: ExportacionCompartida()):
        _avisar(t.privacidadExportada);
      case Exito(valor: ExportacionGuardada(:final ruta)):
        _avisar(t.privacidadGuardadoEn(ruta));
      case Exito(valor: ExportacionFallida()):
        _avisar(t.privacidadExportarFallo);
      case Exito(valor: ExportacionCancelada()) || null:
        break;
      case Fallo(:final error):
        _avisar(mensajeDeError(error, t));
    }
  }

  Future<void> _cambiarSenal(bool activar) async {
    final t = AppLocalizations.of(context);
    final si = activar
        ? await DialogoConfirmacion.mostrar(
            context,
            titulo: t.labConsentimientoTitulo,
            mensaje: t.labConsentimientoMensaje,
            textoConfirmar: t.labConsentimientoActivar,
          )
        : await DialogoConfirmacion.mostrar(
            context,
            titulo: t.privacidadRetirarTitulo,
            mensaje: t.privacidadRetirarMensaje,
            textoConfirmar: t.privacidadRetirar,
            peligroso: true,
          );
    if (!si || !mounted) {
      return;
    }
    await _vm.cambiarConsentimiento.ejecutar(activar);
    if (!mounted) {
      return;
    }
    switch (_vm.cambiarConsentimiento.resultado) {
      case Exito(:final valor):
        _avisar(valor.senales ? t.labConsentimientoActivado : t.privacidadRetirado(valor.senalesBorradas));
      case Fallo(:final error):
        _avisar(mensajeDeError(error, t));
      case null:
        break;
    }
  }

  Future<void> _eliminar() async {
    final t = AppLocalizations.of(context);
    final mensajero = ScaffoldMessenger.of(context);
    final sesion = context.read<ServicioSesion>();
    final seguir = await DialogoConfirmacion.mostrar(
      context,
      titulo: t.cuentaEliminarConfirmarTitulo,
      mensaje: t.cuentaEliminarTexto,
      textoConfirmar: t.cuentaEliminarContinuar,
      peligroso: true,
    );
    if (!seguir || !mounted) {
      return;
    }
    final eliminada = await DialogoEliminarCuenta.mostrar(context, comando: _vm.eliminar);
    if (eliminada) {
      // Con el diálogo ya cerrado: el aviso (lo muestra el mensajero de la app, así que sigue en /login) y luego se
      // cierra la sesión del dispositivo, que lleva a la entrada.
      mensajero.showSnackBar(SnackBar(content: Text(t.cuentaEliminarHecho)));
      await sesion.cuentaEliminada();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, limites) {
        final ancho = limites.maxWidth >= 600;
        return ListenableBuilder(
          listenable: Listenable.merge([_vm, _vm.cargar, _vm.exportar, _vm.cambiarConsentimiento]),
          builder: (context, _) {
            final cuenta = _vm.cuenta;
            if (cuenta == null) {
              if (_vm.cargar.error case final error?) {
                return EstadoError(mensaje: mensajeDeError(error, t), onReintentar: _vm.cargar.ejecutar);
              }
              return const EstadoCargando();
            }
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: PantallaPrivacidad.anchoMaximo),
                child: ListView(
                  key: const ValueKey('lista-privacidad'),
                  padding: ancho
                      ? const EdgeInsets.fromLTRB(KaizenMedidas.e32, 28, KaizenMedidas.e32, KaizenMedidas.e32)
                      : const EdgeInsets.fromLTRB(
                          KaizenMedidas.e20,
                          KaizenMedidas.e24,
                          KaizenMedidas.e20,
                          KaizenMedidas.e32,
                        ),
                  children: [
                    EncabezadoInterno(
                      titulo: t.tituloPrivacidad,
                      subtitulo: t.privacidadSubtitulo,
                      respaldo: Rutas.perfil,
                    ),
                    const SizedBox(height: KaizenMedidas.e20),
                    TarjetaKaizen(
                      key: const ValueKey('aviso-privacidad'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.avisoPrivacidadTitulo, style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: KaizenMedidas.e8),
                          Text(t.avisoPrivacidadTexto, style: Theme.of(context).textTheme.bodyMedium),
                        ],
                      ),
                    ),
                    const SizedBox(height: KaizenMedidas.e16),
                    _Derechos(descargando: _vm.exportar.ejecutando, onDescargar: _descargar),
                    const SizedBox(height: KaizenMedidas.e16),
                    _Senal(cuenta: cuenta, ocupado: _vm.cambiarConsentimiento.ejecutando, onCambiar: _cambiarSenal),
                    const SizedBox(height: KaizenMedidas.e16),
                    _Eliminar(onEliminar: _eliminar),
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

/// Los cuatro derechos y cómo se ejercen aquí.
class _Derechos extends StatelessWidget {
  const _Derechos({required this.descargando, required this.onDescargar});

  final bool descargando;
  final VoidCallback onDescargar;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    Widget derecho(String titulo, String detalle, {Widget? accion}) => Padding(
      padding: const EdgeInsets.only(top: KaizenMedidas.e12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: texto.titleSmall),
          const SizedBox(height: KaizenMedidas.e4),
          Text(detalle, style: texto.bodyMedium),
          if (accion != null) ...[const SizedBox(height: KaizenMedidas.e8), accion],
        ],
      ),
    );
    return TarjetaKaizen(
      key: const ValueKey('derechos-arco'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.privacidadDerechos, style: texto.titleMedium),
          derecho(
            t.privacidadAcceso,
            t.privacidadAccesoTexto,
            accion: FilledButton.icon(
              key: const ValueKey('boton-descargar-datos'),
              onPressed: descargando ? null : onDescargar,
              icon: descargando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download_outlined),
              label: Text(t.privacidadDescargar),
            ),
          ),
          derecho(
            t.privacidadRectificacion,
            t.privacidadRectificacionTexto,
            accion: TextButton(
              key: const ValueKey('boton-ir-perfil'),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 40)),
              onPressed: () => context.go(Rutas.perfil),
              child: Text(t.privacidadIrPerfil),
            ),
          ),
          derecho(t.privacidadCancelacion, t.privacidadCancelacionTexto),
          derecho(t.privacidadOposicion, t.privacidadOposicionTexto),
        ],
      ),
    );
  }
}

class _Senal extends StatelessWidget {
  const _Senal({required this.cuenta, required this.ocupado, required this.onCambiar});

  final Cuenta cuenta;
  final bool ocupado;
  final ValueChanged<bool> onCambiar;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final desde = cuenta.consentimientoSenalesEn?.toLocal();
    final estado = !cuenta.consentimientoSenales
        ? t.privacidadSenalInactiva
        : desde == null
        ? t.privacidadSenalActivaSinFecha
        : t.privacidadSenalActiva('${Fechas.diaYMes(desde.day, desde.month)} de ${desde.year}');
    return TarjetaKaizen(
      key: const ValueKey('tarjeta-senal'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.privacidadSenal, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: KaizenMedidas.e8),
          Text(t.privacidadSenalTexto, style: Theme.of(context).textTheme.bodyMedium),
          SwitchListTile(
            key: const ValueKey('interruptor-senal'),
            contentPadding: EdgeInsets.zero,
            value: cuenta.consentimientoSenales,
            onChanged: ocupado ? null : onCambiar,
            title: Text(t.privacidadSenalInterruptor),
            subtitle: Text(estado),
          ),
        ],
      ),
    );
  }
}

class _Eliminar extends StatelessWidget {
  const _Eliminar({required this.onEliminar});

  final VoidCallback onEliminar;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Container(
      key: const ValueKey('tarjeta-eliminar-cuenta'),
      padding: KaizenMedidas.rellenoTarjeta,
      decoration: BoxDecoration(
        color: KaizenColores.errorFondo,
        borderRadius: BorderRadius.circular(KaizenMedidas.radioTarjeta),
        border: Border.all(color: KaizenColores.error.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.cuentaEliminarTitulo,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: KaizenColores.error),
          ),
          const SizedBox(height: KaizenMedidas.e8),
          Text(t.cuentaEliminarTexto, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: KaizenMedidas.e12),
          FilledButton.icon(
            key: const ValueKey('boton-eliminar-cuenta'),
            onPressed: onEliminar,
            style: FilledButton.styleFrom(backgroundColor: KaizenColores.error),
            icon: const Icon(Icons.delete_forever_outlined),
            label: Text(t.cuentaEliminarBoton),
          ),
        ],
      ),
    );
  }
}
