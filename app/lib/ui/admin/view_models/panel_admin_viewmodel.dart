import 'package:flutter/foundation.dart';

import '../../../data/repositories/admin/admin_repository.dart';
import '../../../data/services/api/errores_api.dart';
import '../../../domain/models/admin.dart';
import '../../../domain/models/analitica.dart';
import '../../../domain/models/categoria.dart';
import '../../../utils/avisos_seguros.dart';
import '../../../utils/command.dart';
import '../../../utils/result.dart';

/// Qué usuarios se ven en la tabla.
enum EstadoUsuarios { todos, activos, suspendidos }

/// `/admin` (Paso 17, bosquejo 09; solo escritorio y web): los indicadores clave, los usuarios enmascarados con
/// suspender y reactivar, los usuarios activos por región, el estado del clúster y el catálogo (contrato §6.10).
///
/// Las partes que dependen de otro sistema no tumban la pantalla: si la analítica (MongoDB) no responde, las cifras
/// que salen de ella quedan en "—"; si el clúster no responde (503), su tarjeta y su indicador se ocultan.
class PanelAdminViewModel extends ChangeNotifier with AvisosSeguros {
  PanelAdminViewModel({required AdminRepository admin, this.porPagina = 8}) : _repo = admin {
    cargar = Command0<void>(_cargar);
    buscarUsuarios = Command0<Pagina<UsuarioAdmin>>(_buscarUsuarios);
    suspender = Command1<UsuarioAdmin, ({String id, String motivo})>(
      (d) => _cambiarUsuario(d.id, suspendido: true, motivo: d.motivo),
    );
    reactivar = Command1<UsuarioAdmin, String>((id) => _cambiarUsuario(id, suspendido: false));
    crearCategoria = Command1<Categoria, String>(_crearCategoria);
    actualizarCategoria = Command1<Categoria, ({String id, String? nombre, bool? activa})>(_actualizarCategoria);
    actualizarSubcategoria = Command1<Subcategoria, ({String id, bool activa})>(_actualizarSubcategoria);
  }

  final AdminRepository _repo;
  final int porPagina;

  late final Command0<void> cargar;
  late final Command0<Pagina<UsuarioAdmin>> buscarUsuarios;
  late final Command1<UsuarioAdmin, ({String id, String motivo})> suspender;
  late final Command1<UsuarioAdmin, String> reactivar;
  late final Command1<Categoria, String> crearCategoria;
  late final Command1<Categoria, ({String id, String? nombre, bool? activa})> actualizarCategoria;
  late final Command1<Subcategoria, ({String id, bool activa})> actualizarSubcategoria;

  MetricasAdmin? _metricas;
  PanelAnalitica? _analitica;
  EstadoCluster? _cluster;
  List<Categoria> _categorias = const [];
  Pagina<UsuarioAdmin>? _usuarios;

  MetricasAdmin? get metricas => _metricas;

  /// `null` si la analítica no respondió (las cifras que salen de ella van en "—").
  PanelAnalitica? get analitica => _analitica;

  /// `null` si `GET /admin/cluster` no respondió: la tarjeta y "Nodos en línea" se ocultan.
  EstadoCluster? get cluster => _cluster;
  List<Categoria> get categorias => _categorias;
  Pagina<UsuarioAdmin>? get usuarios => _usuarios;

  // ───────────────────────── Indicadores clave ─────────────────────────

  /// Usuarios activos: de `/admin/metricas` y, si no lo trae, del resumen de la analítica.
  int? get usuariosActivos => _metricas?.resumen.usuariosActivos ?? _analitica?.resumen.usuariosActivos;
  double? get variacion => _metricas?.resumen.variacion ?? _analitica?.resumen.variacion;
  double? get cumplimientoGlobal => _metricas?.resumen.cumplimientoGlobal ?? _analitica?.resumen.cumplimientoGlobal;
  int get categoriasActivas => _metricas?.resumen.categoriasActivas ?? _categorias.where((c) => c.activa).length;

  /// Usuarios activos por región, de mayor a menor (como el bosquejo). Vacío sin analítica.
  List<RegionAnalitica> get porRegion =>
      [...?_analitica?.resumen.porRegion]..sort((a, b) => b.usuariosActivos.compareTo(a.usuariosActivos));

  // ───────────────────────── Usuarios ─────────────────────────

  String? _region;
  EstadoUsuarios _estado = EstadoUsuarios.todos;
  String _correo = '';
  int _pagina = 1;

  String? get region => _region;
  EstadoUsuarios get estado => _estado;
  String get correo => _correo;
  int get pagina => _pagina;

  FiltroUsuarios get filtro => FiltroUsuarios(
    region: _region,
    suspendido: switch (_estado) {
      EstadoUsuarios.todos => null,
      EstadoUsuarios.activos => false,
      EstadoUsuarios.suspendidos => true,
    },
    email: _correo.trim().isEmpty ? null : _correo,
    pagina: _pagina,
    porPagina: porPagina,
  );

  Future<void> elegirRegion(String? region) {
    _region = region;
    _pagina = 1;
    return buscarUsuarios.ejecutar();
  }

  Future<void> elegirEstado(EstadoUsuarios estado) {
    _estado = estado;
    _pagina = 1;
    return buscarUsuarios.ejecutar();
  }

  /// Búsqueda **exacta** por correo (la API busca por HMAC; no hay búsqueda parcial). Vacío = todos.
  Future<void> buscarCorreo(String correo) {
    _correo = correo.trim();
    _pagina = 1;
    return buscarUsuarios.ejecutar();
  }

  bool get hayAnterior => _pagina > 1;
  bool get haySiguiente => _usuarios != null && _pagina < _usuarios!.paginas;

  Future<void> paginaAnterior() async {
    if (hayAnterior) {
      _pagina--;
      await buscarUsuarios.ejecutar();
    }
  }

  Future<void> paginaSiguiente() async {
    if (haySiguiente) {
      _pagina++;
      await buscarUsuarios.ejecutar();
    }
  }

  // ───────────────────────── Carga ─────────────────────────

  Future<Result<void>> _cargar() async {
    final (metricas, analitica, cluster, categorias, usuarios) = await (
      _repo.metricas(),
      _repo.analitica(),
      _repo.cluster(),
      _repo.categorias(),
      _repo.usuarios(filtro),
    ).wait;
    _metricas = metricas.valorONulo ?? _metricas;
    _analitica = analitica.valorONulo;
    _cluster = cluster.valorONulo;
    _categorias = categorias.valorONulo ?? _categorias;
    _usuarios = usuarios.valorONulo ?? _usuarios;
    notifyListeners();
    // Lo esencial son las métricas y los usuarios; la analítica y el clúster son opcionales.
    for (final r in [metricas, usuarios, categorias]) {
      if (r case Fallo(:final error)) {
        return Result.fallo(error);
      }
    }
    return const Result.exito(null);
  }

  Future<Result<Pagina<UsuarioAdmin>>> _buscarUsuarios() async {
    final r = await _repo.usuarios(filtro);
    if (r case Exito(:final valor)) {
      _usuarios = valor;
      notifyListeners();
    }
    return r;
  }

  Future<Result<UsuarioAdmin>> _cambiarUsuario(String id, {required bool suspendido, String? motivo}) async {
    final r = await _repo.cambiarSuspension(id, suspendido: suspendido, motivo: motivo?.trim());
    if (r case Exito(:final valor)) {
      final p = _usuarios;
      if (p != null) {
        // Si el filtro de estado ya no lo incluye, se vuelve a pedir la página; si no, se reemplaza en su lugar.
        final sigue = switch (_estado) {
          EstadoUsuarios.todos => true,
          EstadoUsuarios.activos => !valor.suspendido,
          EstadoUsuarios.suspendidos => valor.suspendido,
        };
        if (sigue) {
          _usuarios = Pagina(
            elementos: [for (final u in p.elementos) u.id == id ? valor : u],
            pagina: p.pagina,
            porPagina: p.porPagina,
            total: p.total,
          );
          notifyListeners();
        } else {
          await _buscarUsuarios();
        }
      }
    }
    return r;
  }

  // ───────────────────────── Catálogo ─────────────────────────

  Future<void> _recargarCategorias() async {
    final r = await _repo.categorias();
    if (r case Exito(:final valor)) {
      _categorias = valor;
      notifyListeners();
    }
  }

  Future<Result<Categoria>> _crearCategoria(String nombre) async {
    final r = await _repo.crearCategoria(nombre.trim());
    if (r.esExito) {
      await _recargarCategorias();
    }
    return r;
  }

  Future<Result<Categoria>> _actualizarCategoria(({String id, String? nombre, bool? activa}) d) async {
    final r = await _repo.actualizarCategoria(d.id, nombre: d.nombre?.trim(), activa: d.activa);
    if (r.esExito) {
      await _recargarCategorias();
    }
    return r;
  }

  Future<Result<Subcategoria>> _actualizarSubcategoria(({String id, bool activa}) d) async {
    final r = await _repo.actualizarSubcategoria(d.id, activa: d.activa);
    if (r.esExito) {
      await _recargarCategorias();
    }
    return r;
  }

  /// Si el error de un comando es el 403 de intentar suspender a un administrador.
  static bool esRolInsuficiente(ErrorApp? e) => e?.tipo == TipoError.rolInsuficiente;
}
