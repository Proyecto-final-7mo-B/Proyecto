import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import 'servicio_fotos.dart';

/// Cámara y galería en Android e iOS. La foto se copia a `<carpeta de soporte de la app>/capsulas/`, que ninguna
/// otra app puede leer, y no entra en la galería del teléfono.
///
/// Permisos (se piden **en contexto**, al tocar "Cámara" o "Galería", y la pantalla explica antes para qué son):
/// - Cámara: `CAMERA` (Android) y `NSCameraUsageDescription` (iOS).
/// - Galería: en Android el selector de fotos del sistema no necesita permiso; en iOS, `NSPhotoLibraryUsageDescription`.
class ServicioFotosDispositivo implements ServicioFotos {
  ServicioFotosDispositivo({ImagePicker? selector}) : _selector = selector ?? ImagePicker();

  final ImagePicker _selector;

  /// Lado máximo y calidad: una foto de recuerdo, no un original (≈ 300 KB).
  static const double ladoMaximo = 1600;
  static const int calidad = 85;

  @override
  bool get disponible => true;

  Permission? _permisoDe(FuenteFoto fuente) => switch (fuente) {
    FuenteFoto.camara => Permission.camera,
    FuenteFoto.galeria => defaultTargetPlatform == TargetPlatform.iOS ? Permission.photos : null,
  };

  /// Estado de `permission_handler` → [PermisoFoto]. "Limitado" (iOS: solo algunas fotos) cuenta como concedido.
  @visibleForTesting
  static PermisoFoto traducir(PermissionStatus s) => switch (s) {
    PermissionStatus.granted || PermissionStatus.limited => PermisoFoto.concedido,
    PermissionStatus.permanentlyDenied || PermissionStatus.restricted => PermisoFoto.negadoParaSiempre,
    _ => PermisoFoto.porPedir,
  };

  @override
  Future<PermisoFoto> permiso(FuenteFoto fuente) async {
    final p = _permisoDe(fuente);
    return p == null ? PermisoFoto.concedido : traducir(await p.status);
  }

  @override
  Future<PermisoFoto> pedirPermiso(FuenteFoto fuente) async {
    final p = _permisoDe(fuente);
    return p == null ? PermisoFoto.concedido : traducir(await p.request());
  }

  Future<Directory> _carpeta() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/capsulas').create(recursive: true);
  }

  @override
  Future<String?> tomar(FuenteFoto fuente) async {
    final x = await _selector.pickImage(
      source: fuente == FuenteFoto.camara ? ImageSource.camera : ImageSource.gallery,
      maxWidth: ladoMaximo,
      maxHeight: ladoMaximo,
      imageQuality: calidad,
      requestFullMetadata: false, // sin ubicación ni datos de la cámara
    );
    if (x == null) {
      return null;
    }
    final destino = File('${(await _carpeta()).path}/pendiente-${const Uuid().v4()}.jpg');
    await File(x.path).copy(destino.path);
    // La copia temporal de image_picker (en la caché) ya no hace falta.
    await _borrarSiExiste(File(x.path));
    return destino.path;
  }

  @override
  Future<String> asignar(String rutaPendiente, String capsulaId) async {
    final destino = '${(await _carpeta()).path}/$capsulaId.jpg';
    await File(rutaPendiente).rename(destino);
    return destino;
  }

  @override
  Future<String?> buscar(String capsulaId) async {
    final f = File('${(await _carpeta()).path}/$capsulaId.jpg');
    return await f.exists() ? f.path : null;
  }

  @override
  Future<Uint8List?> leer(String ruta) async {
    final f = File(ruta);
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> borrar(String ruta) => _borrarSiExiste(File(ruta));

  static Future<void> _borrarSiExiste(File f) async {
    try {
      if (await f.exists()) {
        await f.delete();
      }
    } on FileSystemException {
      // Si no se pudo borrar, se queda en la carpeta privada; no afecta a la cápsula.
    }
  }

  @override
  Future<void> abrirAjustes() async {
    await openAppSettings();
  }
}
