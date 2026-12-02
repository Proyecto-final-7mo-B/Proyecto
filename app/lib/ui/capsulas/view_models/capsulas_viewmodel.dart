import 'package:flutter/foundation.dart';

import '../../../config/constantes.dart';
import '../../../data/repositories/capsulas/capsulas_repository.dart';
import '../../../data/repositories/habitos/habitos_repository.dart';
import '../../../data/services/api/errores_api.dart';
import '../../../data/services/fotos/servicio_fotos.dart';
import '../../../domain/models/capsula.dart';
import '../../../domain/models/habito.dart';
import '../../../utils/avisos_seguros.dart';
import '../../../utils/command.dart';
import '../../../utils/fechas.dart';
import '../../../utils/reloj.dart';
import '../../../utils/result.dart';
import '../../../utils/validadores.dart';

/// Qué pasó al tocar "Cámara" o "Galería".
enum ResultadoFoto {
  agregada,

  /// El usuario abrió la cámara o la galería y no eligió nada, o no quiso dar el permiso después de la explicación.
  cancelada,

  /// Negó el permiso del sistema (se puede volver a pedir otra vez).
  sinPermiso,

  /// Lo negó para siempre: la pantalla ofrece abrir los Ajustes.
  negadoParaSiempre,
}

/// La cápsula que se acaba de abrir: su mensaje y, si está en este teléfono, su foto.
typedef CapsulaLeida = ({Capsula capsula, String mensaje, DateTime abiertaEn, Uint8List? foto});

/// `/capsulas` y `/capsulas/nueva?habito=…&objetivo=…` (Paso 14, bosquejo 08): sellar un mensaje para el yo futuro y
/// abrirlo al llegar a una racha de 7, 30 o 66 días (contrato §6.9).
///
/// - **Nueva cápsula:** hábito (con [habitoFijo] ya viene elegido: se llega después de crear el hábito), mensaje de 1
///   a 500 caracteres, objetivo y una foto opcional (solo en el teléfono; nunca se sube).
/// - **Mis cápsulas:** primero las listas para abrir, luego las selladas (la que menos le falta primero) y al final
///   las abiertas. Abrir antes de tiempo da 409 "Racha X de Y".
class CapsulasViewModel extends ChangeNotifier with AvisosSeguros {
  CapsulasViewModel({
    required CapsulasRepository capsulas,
    required HabitosRepository habitos,
    required ServicioFotos fotos,
    Reloj reloj = relojDelSistema,
    this.habitoFijo,
    int? objetivoInicial,
  }) : _repo = capsulas,
       _repoHabitos = habitos,
       _servicioFotos = fotos,
       _relojCapsulas = reloj,
       _objetivo = Validadores.rachaObjetivo(objetivoInicial) == null ? objetivoInicial! : objetivoPorOmision {
    cargar = Command0<void>(_cargar);
    sellar = Command0<Capsula>(_sellar);
    abrir = Command1<CapsulaLeida, String>(_abrir);
  }

  final CapsulasRepository _repo;
  final HabitosRepository _repoHabitos;
  final ServicioFotos _servicioFotos;
  final Reloj _relojCapsulas;

  /// El objetivo elegido si no se pidió otro: 30 días (el de en medio).
  static const int objetivoPorOmision = 30;

  /// Se llegó desde "crear hábito con cápsula": el hábito ya está elegido y no se muestra el selector.
  final String? habitoFijo;

  late final Command0<void> cargar;
  late final Command0<Capsula> sellar;
  late final Command1<CapsulaLeida, String> abrir;

  List<Capsula> _capsulas = const [];
  List<Habito> _habitos = const [];
  Habito? _habito;
  String _mensaje = '';
  int _objetivo;
  String? _rutaFoto;
  Uint8List? _vistaFoto;
  CapsulaLeida? _leida;
  bool _desechado = false;

  /// Ordenadas: listas para abrir, selladas (la que menos le falta primero) y abiertas (la más reciente primero).
  List<Capsula> get capsulas => _capsulas;

  /// Los hábitos activos (para elegir a cuál se le sella la cápsula).
  List<Habito> get habitos => _habitos;
  Habito? get habito => _habito;

  /// Con [habitoFijo]: el hábito no está entre los activos (se borró o no es de esta cuenta).
  bool _cargado = false;

  /// Ya hay datos que mostrar (de la copia o del servidor): recargar ya no oculta la pantalla.
  bool get cargado => _cargado;

  bool get habitoNoEncontrado => habitoFijo != null && _habito == null && cargar.resultado is Exito;

  String get mensaje => _mensaje;
  int get caracteresMensaje => Validadores.caracteres(_mensaje);
  int get maximoCaracteres => Limites.mensajeCapsulaMaxCaracteres;

  /// `null` mientras no se haya escrito nada (el contador ya avisa); después, el error del mensaje si lo hay.
  ErrorValidacion? get errorMensaje => _mensaje.isEmpty ? null : Validadores.mensajeCapsula(_mensaje);

  int get objetivo => _objetivo;

  /// Cámara y galería: solo en el teléfono.
  bool get fotosDisponibles => _servicioFotos.disponible;

  /// La foto elegida (aún sin sellar) para mostrarla en miniatura.
  Uint8List? get vistaFoto => _vistaFoto;
  bool get tieneFoto => _rutaFoto != null;

  /// La cápsula que se acaba de abrir (la pantalla muestra su mensaje); `null` si no hay.
  CapsulaLeida? get leida => _leida;

  bool get puedeSellar => _formularioValido && !sellar.ejecutando;

  bool get _formularioValido =>
      _habito != null && Validadores.mensajeCapsula(_mensaje) == null && Validadores.rachaObjetivo(_objetivo) == null;

  DateTime get hoy => Fechas.soloFecha(_relojCapsulas());

  // ───────────────────────── Carga ─────────────────────────

  Future<Result<void>> _cargar() async {
    final r = await Future.wait([_repo.listar(), _repoHabitos.listar(fecha: hoy)]);
    for (final x in r) {
      if (x case Fallo(:final error)) {
        return Result.fallo(error);
      }
    }
    _capsulas = _ordenar(r[0].valorONulo! as List<Capsula>);
    _habitos = (r[1].valorONulo! as List<Habito>).where((h) => h.activo).toList()
      ..sort((a, b) {
        final p = a.prioridad.compareTo(b.prioridad);
        return p != 0 ? p : a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
      });
    final elegido = habitoFijo ?? _habito?.id;
    _habito = _habitos.where((h) => h.id == elegido).firstOrNull ?? (habitoFijo == null ? _habitos.firstOrNull : null);
    _cargado = true;
    notifyListeners();
    return const Result.exito(null);
  }

  static List<Capsula> _ordenar(List<Capsula> lista) {
    int grupo(Capsula c) => c.estado == EstadoCapsula.abierta ? 2 : (c.sePuedeAbrir ? 0 : 1);
    return [...lista]..sort((a, b) {
      final g = grupo(a).compareTo(grupo(b));
      if (g != 0) {
        return g;
      }
      if (grupo(a) == 2) {
        return (b.abiertaEn ?? b.creadaEn).compareTo(a.abiertaEn ?? a.creadaEn);
      }
      final f = a.faltan.compareTo(b.faltan);
      return f != 0 ? f : a.creadaEn.compareTo(b.creadaEn);
    });
  }

  // ───────────────────────── Formulario ─────────────────────────

  void elegirHabito(String id) {
    final h = _habitos.where((x) => x.id == id).firstOrNull;
    if (h == null || h.id == _habito?.id) {
      return;
    }
    _habito = h;
    notifyListeners();
  }

  set mensaje(String valor) {
    if (valor == _mensaje) {
      return;
    }
    _mensaje = valor;
    sellar.limpiar();
    notifyListeners();
  }

  void elegirObjetivo(int dias) {
    if (Validadores.rachaObjetivo(dias) != null || dias == _objetivo) {
      return;
    }
    _objetivo = dias;
    notifyListeners();
  }

  /// "Cámara" o "Galería". Si hace falta el permiso, primero [explicar] (la pantalla dice para qué es; `false` = el
  /// usuario no quiso) y después se pide al sistema. La foto pendiente anterior se reemplaza.
  Future<ResultadoFoto> agregarFoto(FuenteFoto fuente, {required Future<bool> Function() explicar}) async {
    if (!_servicioFotos.disponible) {
      return ResultadoFoto.cancelada;
    }
    var permiso = await _servicioFotos.permiso(fuente);
    if (permiso == PermisoFoto.negadoParaSiempre) {
      return ResultadoFoto.negadoParaSiempre;
    }
    if (permiso == PermisoFoto.porPedir) {
      if (!await explicar()) {
        return ResultadoFoto.cancelada;
      }
      permiso = await _servicioFotos.pedirPermiso(fuente);
      if (permiso != PermisoFoto.concedido) {
        return permiso == PermisoFoto.negadoParaSiempre ? ResultadoFoto.negadoParaSiempre : ResultadoFoto.sinPermiso;
      }
    }
    final ruta = await _servicioFotos.tomar(fuente);
    if (ruta == null) {
      return ResultadoFoto.cancelada;
    }
    if (_desechado) {
      await _servicioFotos.borrar(ruta);
      return ResultadoFoto.cancelada;
    }
    final anterior = _rutaFoto;
    _rutaFoto = ruta;
    _vistaFoto = await _servicioFotos.leer(ruta);
    if (anterior != null) {
      await _servicioFotos.borrar(anterior);
    }
    notifyListeners();
    return ResultadoFoto.agregada;
  }

  Future<void> quitarFoto() async {
    final ruta = _rutaFoto;
    if (ruta == null) {
      return;
    }
    _rutaFoto = null;
    _vistaFoto = null;
    notifyListeners();
    await _servicioFotos.borrar(ruta);
  }

  Future<void> abrirAjustes() => _servicioFotos.abrirAjustes();

  Future<Result<Capsula>> _sellar() async {
    final h = _habito;
    if (h == null || !_formularioValido) {
      return const Result.fallo(ErrorApp(TipoError.validacion));
    }
    final r = await _repo.crear(
      NuevaCapsula(habitoId: h.id, mensaje: _mensaje.trim(), rachaObjetivo: _objetivo, tieneFoto: _rutaFoto != null),
      rutaFoto: _rutaFoto,
    );
    if (r case Exito(:final valor)) {
      // La foto ya es de la cápsula (el repositorio la movió): el formulario queda limpio para otra.
      _rutaFoto = null;
      _vistaFoto = null;
      _mensaje = '';
      _capsulas = _ordenar([..._capsulas.where((c) => c.id != valor.id), valor]);
      notifyListeners();
    }
    return r;
  }

  // ───────────────────────── Abrir ─────────────────────────

  Future<Result<CapsulaLeida>> _abrir(String id) async {
    final c = _capsulas.where((x) => x.id == id).firstOrNull;
    if (c == null) {
      return const Result.fallo(ErrorApp(TipoError.noEncontrado));
    }
    final r = await _repo.abrir(id);
    switch (r) {
      case Exito(:final valor):
        final ruta = c.tieneFoto ? await _repo.foto(id) : null;
        final abierta = c.abierta(valor.abiertaEn);
        final leida = (
          capsula: abierta,
          mensaje: valor.mensaje,
          abiertaEn: valor.abiertaEn,
          foto: ruta == null ? null : await _servicioFotos.leer(ruta),
        );
        _leida = leida;
        _capsulas = _ordenar([for (final x in _capsulas) x.id == id ? abierta : x]);
        notifyListeners();
        return Result.exito(leida);
      case Fallo(:final error):
        return Result.fallo(error);
    }
  }

  void cerrarLeida() {
    if (_leida == null) {
      return;
    }
    _leida = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _desechado = true;
    // Una foto elegida que no se selló no se queda en la carpeta privada.
    final ruta = _rutaFoto;
    if (ruta != null) {
      _servicioFotos.borrar(ruta);
    }
    cargar.dispose();
    sellar.dispose();
    abrir.dispose();
    super.dispose();
  }
}
