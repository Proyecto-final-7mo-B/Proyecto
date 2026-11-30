import 'package:flutter/material.dart';

import '../../../data/services/api/errores_api.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/command.dart';
import '../../../utils/validadores.dart';
import '../../core/mensajes.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/campo_validado.dart';
import '../../core/widgets/mensaje_error.dart';

/// "Cambiar contraseña" (Paso 16, `PUT /cuenta/contrasena`): la actual, la nueva (18–128, distinta del correo) y su
/// confirmación. Si la actual no es correcta (401) el error sale junto a ese campo; si la API rechaza la nueva (422,
/// p. ej., por común), junto a la nueva. Devuelve `true` si se cambió.
class DialogoContrasena extends StatefulWidget {
  const DialogoContrasena({required this.comando, required this.correo, super.key});

  final Command1<void, ({String actual, String nueva})> comando;

  /// La nueva no puede ser igual al correo (contrato §2.3).
  final String correo;

  static Future<bool> mostrar(
    BuildContext context, {
    required Command1<void, ({String actual, String nueva})> comando,
    required String correo,
  }) async {
    comando.limpiar();
    final r = await showDialog<bool>(
      context: context,
      builder: (_) => DialogoContrasena(comando: comando, correo: correo),
    );
    return r ?? false;
  }

  @override
  State<DialogoContrasena> createState() => _DialogoContrasenaState();
}

class _DialogoContrasenaState extends State<DialogoContrasena> {
  final _form = GlobalKey<FormState>();
  final _actual = TextEditingController();
  final _nueva = TextEditingController();
  final _confirmar = TextEditingController();

  @override
  void dispose() {
    _actual.dispose();
    _nueva.dispose();
    _confirmar.dispose();
    super.dispose();
  }

  Future<void> _cambiar() async {
    if (!(_form.currentState?.validate() ?? false)) {
      return;
    }
    await widget.comando.ejecutar((actual: _actual.text, nueva: _nueva.text));
    if (mounted && widget.comando.completado) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.comando,
      builder: (context, _) {
        final error = widget.comando.error;
        final actualIncorrecta = error?.tipo == TipoError.credencialesInvalidas;
        final errorNueva = error?.tipo == TipoError.validacion ? error!.errorDe('nueva') : null;
        // Lo que no es de un campo (bloqueo, sin red…) va abajo, como mensaje.
        final general = error == null || actualIncorrecta || errorNueva != null ? null : mensajeDeError(error, t);
        final ocupado = widget.comando.ejecutando;
        return AlertDialog(
          key: const ValueKey('dialogo-contrasena'),
          title: Text(t.perfilCambiarContrasena),
          content: SizedBox(
            width: 420,
            child: Form(
              key: _form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CampoValidado(
                      key: const ValueKey('campo-actual'),
                      etiqueta: t.contrasenaActual,
                      controller: _actual,
                      contrasena: true,
                      autocompletar: const [AutofillHints.password],
                      accionTeclado: TextInputAction.next,
                      validador: validadorDe(Validadores.contrasenaParaEntrar, t),
                      errorServidor: actualIncorrecta ? t.contrasenaActualIncorrecta : null,
                      onCambio: (_) => widget.comando.limpiar(),
                    ),
                    const SizedBox(height: KaizenMedidas.e16),
                    CampoValidado(
                      key: const ValueKey('campo-nueva'),
                      etiqueta: t.contrasenaNueva,
                      controller: _nueva,
                      contrasena: true,
                      ayuda: t.contrasenaNuevaAyuda,
                      autocompletar: const [AutofillHints.newPassword],
                      accionTeclado: TextInputAction.next,
                      validador: validadorDe((v) => Validadores.contrasena(v, correo: widget.correo), t),
                      errorServidor: errorNueva,
                      onCambio: (_) => widget.comando.limpiar(),
                    ),
                    const SizedBox(height: KaizenMedidas.e16),
                    CampoValidado(
                      key: const ValueKey('campo-confirmar'),
                      etiqueta: t.contrasenaConfirmar,
                      controller: _confirmar,
                      contrasena: true,
                      autocompletar: const [AutofillHints.newPassword],
                      accionTeclado: TextInputAction.done,
                      validador: validadorDe((v) => Validadores.confirmacion(v, _nueva.text), t),
                      onEnviar: (_) => _cambiar(),
                    ),
                    if (general != null) ...[const SizedBox(height: KaizenMedidas.e16), MensajeError(general)],
                  ],
                ),
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          actions: [
            OutlinedButton(
              onPressed: ocupado ? null : () => Navigator.of(context).pop(false),
              style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44)),
              child: Text(t.cancelar),
            ),
            FilledButton(
              key: const ValueKey('boton-cambiar-contrasena'),
              onPressed: ocupado ? null : _cambiar,
              style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
              child: Text(t.contrasenaCambiar),
            ),
          ],
        );
      },
    );
  }
}
