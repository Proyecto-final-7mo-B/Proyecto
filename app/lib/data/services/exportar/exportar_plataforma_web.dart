import 'servicio_exportar.dart';
import 'servicio_exportar_compartir.dart';

/// En web: el menú de compartir del navegador o, si no lo tiene, la descarga.
ServicioExportar crearServicioExportar() => ServicioExportarCompartir();
