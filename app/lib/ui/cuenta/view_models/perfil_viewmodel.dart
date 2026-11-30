import 'package:flutter/foundation.dart';

import '../../../data/repositories/cuenta/cuenta_repository.dart';
import '../../../domain/models/usuario.dart';
import '../../../utils/command.dart';
import '../../../utils/paises_estados.dart';
import '../../../utils/result.dart';
import '../../../utils/validadores.dart';

/// `/perfil` (Paso 16): los datos de la cuenta (`GET /cuenta`), cambiar el nombre (`PATCH /cuenta`) y la contraseña
/// (`PUT /cuenta/contrasena`, contrato §6.2). El correo y el país no se cambian desde la app: el país define la región
/// (el fragmento de la base) y moverla la impide la base (KZ006); si hace falta, lo atiende el administrador.
class PerfilViewModel extends ChangeNotifier {
  PerfilViewModel({
    required CuentaRepository cuenta,
    CatalogoRegiones? catalogo,
    Future<void> Function(String nombre)? alCambiarNombre,
  }) : _repo = cuenta,
       _regiones = catalogo,
       _avisarNombre = alCambiarNombre {
    cargar = Command0<Cuenta>(_cargar);
    guardarNombre = Command1<Cuenta, String>(_guardarNombre);
    cambiarContrasena = Command1<void, ({String actual, String nueva})>(_cambiarContrasena);
  }

  final CuentaRepository _repo;
  final CatalogoRegiones? _regiones;

  /// Avisa a la sesión del nombre nuevo (riel, avatar y usuario guardado).
  final Future<void> Function(String nombre)? _avisarNombre;

  late final Command0<Cuenta> cargar;
  late final Command1<Cuenta, String> guardarNombre;
  late final Command1<void, ({String actual, String nueva})> cambiarContrasena;

  Cuenta? _cuenta;
  Cuenta? get cuenta => _cuenta;

  /// "México" si está en el catálogo; si no, el código ("MX").
  String? get nombrePais {
    final c = _cuenta;
    if (c == null) {
      return null;
    }
    return _regiones?.pais(c.pais)?.nombre ?? c.pais;
  }

  /// "MX Norte", "MX Centro-Sur" o "LATAM".
  String? get nombreRegionCuenta => _cuenta == null ? null : nombreRegion(_cuenta!.region);

  /// Se puede guardar [texto] como nombre: válido (1–80) y distinto del actual.
  bool puedeGuardarNombre(String texto) {
    final c = _cuenta;
    return c != null && Validadores.nombreUsuario(texto) == null && texto.trim() != c.nombre;
  }

  Future<Result<Cuenta>> _cargar() async {
    final r = await _repo.obtener();
    if (r case Exito(:final valor)) {
      _cuenta = valor;
      notifyListeners();
    }
    return r;
  }

  Future<Result<Cuenta>> _guardarNombre(String nombre) async {
    final limpio = nombre.trim();
    final r = await _repo.cambiarNombre(limpio);
    if (r case Exito(:final valor)) {
      _cuenta = valor;
      await _avisarNombre?.call(valor.nombre);
      notifyListeners();
    }
    return r;
  }

  /// La API revoca las **demás** sesiones; la de este dispositivo sigue abierta.
  Future<Result<void>> _cambiarContrasena(({String actual, String nueva}) datos) =>
      _repo.cambiarContrasena(actual: datos.actual, nueva: datos.nueva);
}
