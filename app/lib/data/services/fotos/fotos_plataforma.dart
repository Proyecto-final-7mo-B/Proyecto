// El servicio de fotos de cada plataforma. En web no hay `dart:io`: ahí no hay cámara ni galería para la cápsula.
export 'fotos_plataforma_web.dart' if (dart.library.io) 'fotos_plataforma_io.dart';
