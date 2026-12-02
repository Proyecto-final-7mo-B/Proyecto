import 'package:flutter/foundation.dart';

/// Un ViewModel que ya no avisa después de desecharse.
///
/// Con la carga instantánea (`Command0.ejecutarConCopia`) la carga del servidor puede terminar cuando la pantalla
/// ya se cerró (por ejemplo, al cambiar rápido de pestaña o al salir de la sesión). Sin esto, el aviso final
/// truena con "used after being disposed".
mixin AvisosSeguros on ChangeNotifier {
  bool _desechado = false;

  /// La pantalla ya se cerró.
  bool get desechado => _desechado;

  @override
  void dispose() {
    _desechado = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_desechado) {
      super.notifyListeners();
    }
  }
}
