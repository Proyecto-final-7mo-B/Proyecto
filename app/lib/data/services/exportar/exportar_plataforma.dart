// El servicio para "Descargar mis datos" de cada plataforma. En web no hay `dart:io`: ahí siempre se comparte o se
// descarga con el navegador.
export 'exportar_plataforma_web.dart' if (dart.library.io) 'exportar_plataforma_io.dart';
