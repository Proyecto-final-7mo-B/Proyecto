import 'package:flutter/foundation.dart';

import '../data/services/api/errores_api.dart';
import 'copia_previa.dart';
import 'result.dart';

/// Una acción de la interfaz (entrar, guardar, marcar un hábito) con su estado: ejecutando, completado o con error.
/// La pantalla escucha el comando para mostrar un indicador de carga, deshabilitar el botón o el mensaje de error.
///
/// Mientras se ejecuta, una segunda llamada se ignora (evita doble envío al tocar dos veces).
abstract class Command<T> extends ChangeNotifier {
  bool _ejecutando = false;
  Result<T>? _resultado;
  bool _desechado = false;

  /// La pantalla se cerró mientras se ejecutaba (por ejemplo, al cambiar rápido de pestaña): ya no se avisa a nadie.
  @override
  void dispose() {
    _desechado = true;
    super.dispose();
  }

  void _avisar() {
    if (!_desechado) {
      notifyListeners();
    }
  }

  bool get ejecutando => _ejecutando;
  Result<T>? get resultado => _resultado;
  bool get completado => _resultado is Exito<T>;
  bool get conError => _resultado is Fallo<T>;
  ErrorApp? get error => _resultado?.errorONulo;

  /// Olvida el último resultado (p. ej., al cerrar el mensaje de error).
  void limpiar() {
    if (_resultado == null) {
      return;
    }
    _resultado = null;
    _avisar();
  }

  Future<void> _ejecutar(Future<Result<T>> Function() accion) async {
    if (_ejecutando || _desechado) {
      return;
    }
    _ejecutando = true;
    _resultado = null;
    _avisar();
    try {
      _resultado = await accion();
    } finally {
      _ejecutando = false;
      _avisar();
    }
  }
}

/// Comando sin argumentos.
class Command0<T> extends Command<T> {
  Command0(this._accion);

  final Future<Result<T>> Function() _accion;

  Future<void> ejecutar() => _ejecutar(_accion);

  /// Carga instantánea ([desdeLaCopia]): primero corre la acción **sin red**, con lo guardado, para que la pantalla
  /// se vea al momento; luego la corre normal contra el servidor y la pantalla se actualiza sola.
  ///
  /// El resultado del primer paso no se guarda: si no había copia, la pantalla sigue "cargando" y solo cuenta el del
  /// servidor (un error ahí se muestra como siempre). Un error de programación en el primer paso se reporta, pero
  /// no impide el segundo.
  Future<void> ejecutarConCopia() async {
    if (_ejecutando || _desechado) {
      return;
    }
    _ejecutando = true;
    _resultado = null;
    _avisar();
    try {
      await desdeLaCopia(_accion);
    } on Object catch (e, pila) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: pila,
          library: 'kaizen',
          context: ErrorDescription('al mostrar la copia'),
        ),
      );
    } finally {
      _ejecutando = false;
    }
    if (!_desechado) {
      await ejecutar();
    }
  }
}

/// Comando con un argumento.
class Command1<T, A> extends Command<T> {
  Command1(this._accion);

  final Future<Result<T>> Function(A argumento) _accion;

  Future<void> ejecutar(A argumento) => _ejecutar(() => _accion(argumento));
}
