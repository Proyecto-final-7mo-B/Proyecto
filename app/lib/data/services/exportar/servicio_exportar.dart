import 'dart:typed_data';

/// Cómo terminó "Descargar mis datos".
sealed class ResultadoExportar {
  const ResultadoExportar();
}

/// Se abrió la hoja de compartir del sistema (teléfono, Windows, macOS) o el navegador lo descargó (web).
final class ExportacionCompartida extends ResultadoExportar {
  const ExportacionCompartida();
}

/// Se guardó en una carpeta del equipo (Linux, donde el sistema no tiene hoja de compartir archivos).
final class ExportacionGuardada extends ResultadoExportar {
  const ExportacionGuardada(this.ruta);

  final String ruta;
}

/// La persona cerró la hoja de compartir sin elegir nada.
final class ExportacionCancelada extends ResultadoExportar {
  const ExportacionCancelada();
}

/// No se pudo entregar el archivo (sin permisos, sin carpeta de descargas…).
final class ExportacionFallida extends ResultadoExportar {
  const ExportacionFallida();
}

/// Entrega un archivo que la app generó (derecho de acceso ARCO: el JSON de `GET /cuenta/datos`).
///
/// Cada plataforma lo hace a su manera (ver `exportar_plataforma.dart`); las pruebas usan [ServicioExportarEnMemoria].
abstract interface class ServicioExportar {
  Future<ResultadoExportar> entregar({required String nombre, required Uint8List bytes, required String tipo});
}

/// Para las pruebas y los *fakes*: guarda el último archivo y responde lo que se le pida.
class ServicioExportarEnMemoria implements ServicioExportar {
  ServicioExportarEnMemoria({this.respuesta = const ExportacionCompartida()});

  ResultadoExportar respuesta;
  String? ultimoNombre;
  Uint8List? ultimosBytes;
  String? ultimoTipo;

  @override
  Future<ResultadoExportar> entregar({required String nombre, required Uint8List bytes, required String tipo}) async {
    ultimoNombre = nombre;
    ultimosBytes = bytes;
    ultimoTipo = tipo;
    return respuesta;
  }
}
