import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'servicio_exportar.dart';
import 'servicio_exportar_compartir.dart';

/// En Linux `share_plus` no comparte archivos: el JSON se guarda en Descargas. En las demás, la hoja de compartir.
ServicioExportar crearServicioExportar() =>
    defaultTargetPlatform == TargetPlatform.linux ? ServicioExportarArchivo() : ServicioExportarCompartir();

/// Guarda el archivo en la carpeta de descargas del usuario (o en la de documentos si no hay). Si ya existe uno con
/// ese nombre, agrega " (2)", " (3)"… para no sobrescribirlo.
class ServicioExportarArchivo implements ServicioExportar {
  ServicioExportarArchivo({Future<Directory?> Function()? carpeta}) : _carpeta = carpeta ?? _carpetaDelSistema;

  final Future<Directory?> Function() _carpeta;

  static Future<Directory?> _carpetaDelSistema() async =>
      await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();

  @override
  Future<ResultadoExportar> entregar({required String nombre, required Uint8List bytes, required String tipo}) async {
    try {
      final dir = await _carpeta();
      if (dir == null) {
        return const ExportacionFallida();
      }
      await dir.create(recursive: true);
      final punto = nombre.lastIndexOf('.');
      final base = punto > 0 ? nombre.substring(0, punto) : nombre;
      final extension = punto > 0 ? nombre.substring(punto) : '';
      var archivo = File('${dir.path}${Platform.pathSeparator}$nombre');
      for (var n = 2; archivo.existsSync(); n++) {
        archivo = File('${dir.path}${Platform.pathSeparator}$base ($n)$extension');
      }
      await archivo.writeAsBytes(bytes, flush: true);
      return ExportacionGuardada(archivo.path);
    } on FileSystemException {
      return const ExportacionFallida();
    }
  }
}
