import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

import 'servicio_exportar.dart';

/// Con la hoja de compartir del sistema (`share_plus`): Android, iOS, Windows y macOS. En web usa el menú de
/// compartir del navegador y, si no lo tiene (Chrome de escritorio), **descarga** el archivo.
class ServicioExportarCompartir implements ServicioExportar {
  @override
  Future<ResultadoExportar> entregar({required String nombre, required Uint8List bytes, required String tipo}) async {
    try {
      final r = await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: tipo, name: nombre)],
          fileNameOverrides: [nombre],
          downloadFallbackEnabled: true,
        ),
      );
      return r.status == ShareResultStatus.dismissed ? const ExportacionCancelada() : const ExportacionCompartida();
    } on Object {
      return const ExportacionFallida();
    }
  }
}
