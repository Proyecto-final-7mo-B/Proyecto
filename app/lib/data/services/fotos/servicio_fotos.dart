import 'dart:typed_data';

/// De dónde sale la foto de la cápsula.
enum FuenteFoto { camara, galeria }

/// Estado del permiso del sistema para una [FuenteFoto].
enum PermisoFoto {
  /// Se puede usar ya.
  concedido,

  /// Todavía no se pide, o se negó una vez: se puede volver a pedir (con la explicación antes).
  porPedir,

  /// El usuario lo negó para siempre (o el sistema lo restringe): solo se cambia en los Ajustes del teléfono.
  negadoParaSiempre,
}

/// La foto de la cápsula (recurso del dispositivo, IV.c.4). **Nunca se sube**: vive en la carpeta privada de la app y
/// el servidor solo sabe `tiene_foto` (contrato §6.9).
///
/// - Android e iOS: `ServicioFotosDispositivo` (`image_picker` + `permission_handler` + `path_provider`).
/// - Escritorio, web y pruebas: [ServicioFotosEnMemoria]. En escritorio y web `disponible` es `false`: la cápsula se
///   sella solo con el mensaje y la pantalla lo avisa.
///
/// Las rutas son de la carpeta privada: `capsulas/pendiente-<uuid>.jpg` mientras la cápsula no se sella y
/// `capsulas/<id de la cápsula>.jpg` después ([asignar]).
abstract interface class ServicioFotos {
  /// `false` = esta plataforma no tiene cámara ni galería para la cápsula.
  bool get disponible;

  Future<PermisoFoto> permiso(FuenteFoto fuente);

  /// Pide el permiso al sistema (la pantalla explica antes para qué es). Devuelve el estado que quedó.
  Future<PermisoFoto> pedirPermiso(FuenteFoto fuente);

  /// Abre la cámara o la galería y copia la foto a la carpeta privada. `null` si el usuario canceló.
  Future<String?> tomar(FuenteFoto fuente);

  /// La cápsula ya se selló: la foto pendiente pasa a llevar el id de la cápsula. Devuelve la ruta nueva.
  Future<String> asignar(String rutaPendiente, String capsulaId);

  /// La foto de [capsulaId] si está en la carpeta privada (p. ej., después de volver a iniciar sesión).
  Future<String?> buscar(String capsulaId);

  /// Los bytes de la foto para mostrarla; `null` si ya no existe.
  Future<Uint8List?> leer(String ruta);

  Future<void> borrar(String ruta);

  /// Abre los Ajustes de la app en el sistema (cuando el permiso se negó para siempre).
  Future<void> abrirAjustes();
}

/// Para escritorio, web y pruebas: guarda las "fotos" en memoria y simula los permisos.
class ServicioFotosEnMemoria implements ServicioFotos {
  ServicioFotosEnMemoria({
    this.disponible = false,
    this.permisoInicial = PermisoFoto.porPedir,
    this.respuestaAlPedir = PermisoFoto.concedido,
    Uint8List? foto,
  }) : _foto = foto ?? Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xD9]);

  @override
  final bool disponible;

  /// Estado del permiso antes de pedirlo.
  PermisoFoto permisoInicial;

  /// Lo que "contesta" el usuario al pedirle el permiso.
  PermisoFoto respuestaAlPedir;

  /// `true`: el usuario abre la cámara o la galería y cancela.
  bool cancelar = false;

  final Uint8List _foto;
  final Map<FuenteFoto, PermisoFoto> _permisos = {};

  /// Ruta → bytes (la "carpeta privada").
  final Map<String, Uint8List> archivos = {};

  /// Cuántas veces se pidió el permiso al sistema y cuántas se abrieron los Ajustes.
  int permisosPedidos = 0;
  int ajustesAbiertos = 0;
  int _siguiente = 0;

  @override
  Future<PermisoFoto> permiso(FuenteFoto fuente) async => _permisos[fuente] ?? permisoInicial;

  @override
  Future<PermisoFoto> pedirPermiso(FuenteFoto fuente) async {
    permisosPedidos++;
    return _permisos[fuente] = respuestaAlPedir;
  }

  @override
  Future<String?> tomar(FuenteFoto fuente) async {
    if (!disponible || cancelar) {
      return null;
    }
    final ruta = 'capsulas/pendiente-${++_siguiente}.jpg';
    archivos[ruta] = _foto;
    return ruta;
  }

  @override
  Future<String> asignar(String rutaPendiente, String capsulaId) async {
    final ruta = rutaDe(capsulaId);
    final bytes = archivos.remove(rutaPendiente);
    if (bytes != null) {
      archivos[ruta] = bytes;
    }
    return ruta;
  }

  @override
  Future<String?> buscar(String capsulaId) async => archivos.containsKey(rutaDe(capsulaId)) ? rutaDe(capsulaId) : null;

  @override
  Future<Uint8List?> leer(String ruta) async => archivos[ruta];

  @override
  Future<void> borrar(String ruta) async => archivos.remove(ruta);

  @override
  Future<void> abrirAjustes() async => ajustesAbiertos++;

  /// Ruta de la foto de una cápsula ya sellada.
  static String rutaDe(String capsulaId) => 'capsulas/$capsulaId.jpg';
}
