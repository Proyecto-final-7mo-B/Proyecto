import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../data/repositories/cuenta/cuenta_repository.dart';
import '../../../data/services/exportar/servicio_exportar.dart';
import '../../../domain/models/usuario.dart';
import '../../../utils/command.dart';
import '../../../utils/result.dart';

/// `/perfil/privacidad` (Paso 16): el aviso de privacidad y los derechos ARCO (contrato §6.2).
///
/// - **Acceso:** [exportar] descarga todo en JSON (`GET /cuenta/datos`).
/// - **Rectificación:** el nombre, en Perfil.
/// - **Cancelación:** [eliminar] borra la cuenta y todo lo suyo (`DELETE /cuenta`, con la contraseña).
/// - **Oposición:** [cambiarConsentimiento] activa o retira la señal del día; retirarla borra las señales.
class PrivacidadViewModel extends ChangeNotifier {
  PrivacidadViewModel({required CuentaRepository cuenta, required ServicioExportar exportador})
    : _repo = cuenta,
      _entrega = exportador {
    cargar = Command0<Cuenta>(_cargar);
    cambiarConsentimiento = Command1<ResultadoConsentimiento, bool>(_cambiarConsentimiento);
    exportar = Command0<ResultadoExportar>(_exportar);
    eliminar = Command1<void, String>(_eliminar);
  }

  final CuentaRepository _repo;
  final ServicioExportar _entrega;

  /// El nombre del archivo, el mismo que manda la API en `Content-Disposition`.
  static const String nombreArchivo = 'kaizen-mis-datos.json';

  late final Command0<Cuenta> cargar;
  late final Command1<ResultadoConsentimiento, bool> cambiarConsentimiento;
  late final Command0<ResultadoExportar> exportar;
  late final Command1<void, String> eliminar;

  Cuenta? _cuenta;
  Cuenta? get cuenta => _cuenta;

  bool get consiente => _cuenta?.consentimientoSenales ?? false;

  Future<Result<Cuenta>> _cargar() async {
    final r = await _repo.obtener();
    if (r case Exito(:final valor)) {
      _cuenta = valor;
      notifyListeners();
    }
    return r;
  }

  Future<Result<ResultadoConsentimiento>> _cambiarConsentimiento(bool senales) async {
    final r = await _repo.cambiarConsentimiento(senales: senales);
    if (r case Exito(:final valor)) {
      // La fecha exacta del consentimiento la tiene el servidor: se vuelve a pedir la cuenta.
      final c = _cuenta;
      if (c != null) {
        _cuenta = Cuenta(
          id: c.id,
          nombre: c.nombre,
          email: c.email,
          pais: c.pais,
          region: c.region,
          rol: c.rol,
          fechaRegistro: c.fechaRegistro,
          consentimientoSenales: valor.senales,
          consentimientoSenalesEn: valor.senales ? c.consentimientoSenalesEn : null,
        );
        notifyListeners();
      }
      await _cargar();
    }
    return r;
  }

  /// El JSON con sangría (para que se pueda leer al abrirlo) y en UTF-8.
  static Uint8List aBytes(Map<String, dynamic> datos) =>
      Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(datos)));

  Future<Result<ResultadoExportar>> _exportar() async {
    switch (await _repo.exportarDatos()) {
      case Exito(:final valor):
        return Result.exito(
          await _entrega.entregar(nombre: nombreArchivo, bytes: aBytes(valor), tipo: 'application/json'),
        );
      case Fallo(:final error):
        return Result.fallo(error);
    }
  }

  /// Solo borra en el servidor. La pantalla cierra después la sesión del dispositivo
  /// (`ServicioSesion.cuentaEliminada`), cuando ya cerró el diálogo: si la cerrara aquí, el router saltaría a `/login`
  /// con el diálogo todavía abierto.
  Future<Result<void>> _eliminar(String contrasena) => _repo.eliminar(contrasena: contrasena);
}
