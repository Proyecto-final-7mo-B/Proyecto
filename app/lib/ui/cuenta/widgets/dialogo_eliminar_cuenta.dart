import 'package:flutter/material.dart';

import '../../../data/services/api/errores_api.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/command.dart';
import '../../../utils/validadores.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/campo_validado.dart';
import '../../core/widgets/mensaje_error.dart';

/// Segunda confirmación de "Eliminar mi cuenta" (Paso 16, `DELETE /cuenta`): la contraseña y la casilla "Entiendo que
/// se borra todo". El botón rojo solo se habilita con las dos. Devuelve `true` si la cuenta se eliminó.
class DialogoEliminarCuenta extends StatefulWidget {
  const DialogoEliminarCuenta({required this.comando, super.key});

  final Command1<void, String> comando;

  static Future<bool> mostrar(BuildContext context, {required Command1<void, String> comando}) async {
    comando.limpiar();
    final r = await showDialog<bool>(
      context: context,
      builder: (_) => DialogoEliminarCuenta(comando: comando),
    );
    return r ?? false;
  }

  @override
  State<DialogoEliminarCuenta> createState() => _DialogoEliminarCuentaState();
}

class _DialogoEliminarCuentaState extends State<DialogoEliminarCuenta> {
  final _contrasena = TextEditingController();
  bool _entiendo = false;

  @override
  void dispose() {
    _contrasena.dispose();
    super.dispose();
  }

  bool get _listo => _entiendo && Validadores.contrasenaParaEntrar(_contrasena.text) == null;

  Future<void> _eliminar() async {
    if (!_listo) {
      return;
    }
    await widget.comando.ejecutar(_contrasena.text);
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
        final incorrecta = error?.tipo == TipoError.credencialesInvalidas;
        final general = error == null || incorrecta ? null : mensajeDeError(error, t);
        final ocupado = widget.comando.ejecutando;
        return AlertDialog(
          key: const ValueKey('dialogo-eliminar-cuenta'),
          title: Text(t.cuentaEliminarDialogoTitulo),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t.cuentaEliminarConfirmarMensaje),
                  const SizedBox(height: KaizenMedidas.e16),
                  CampoValidado(
                    key: const ValueKey('campo-contrasena-eliminar'),
                    etiqueta: t.cuentaEliminarContrasena,
                    controller: _contrasena,
                    contrasena: true,
                    autocompletar: const [AutofillHints.password],
                    errorServidor: incorrecta ? t.errorCredenciales : null,
                    onCambio: (_) {
                      widget.comando.limpiar();
                      setState(() {});
                    },
                    onEnviar: (_) => _eliminar(),
                  ),
                  const SizedBox(height: KaizenMedidas.e8),
                  CheckboxListTile(
                    key: const ValueKey('casilla-entiendo'),
                    value: _entiendo,
                    onChanged: ocupado ? null : (v) => setState(() => _entiendo = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(t.cuentaEliminarEntiendo),
                  ),
                  if (general != null) ...[const SizedBox(height: KaizenMedidas.e8), MensajeError(general)],
                ],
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
              key: const ValueKey('boton-eliminar-definitivo'),
              onPressed: ocupado || !_listo ? null : _eliminar,
              style: FilledButton.styleFrom(minimumSize: const Size(96, 44), backgroundColor: KaizenColores.error),
              child: Text(t.cuentaEliminarDefinitivo),
            ),
          ],
        );
      },
    );
  }
}
