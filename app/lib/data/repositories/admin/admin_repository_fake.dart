import 'package:flutter/services.dart';

import '../../../domain/models/admin.dart';
import '../../../domain/models/analitica.dart';
import '../../../domain/models/categoria.dart';
import '../../../domain/models/usuario.dart';
import '../../../utils/result.dart';
import '../../../utils/validadores.dart';
import '../../fake/analitica_demo.dart';
import '../../fake/datos_demo.dart';
import '../../services/api/errores_api.dart';
import 'admin_repository.dart';

class AdminRepositoryFake implements AdminRepository {
  AdminRepositoryFake(this._datos, {Future<Uint8List> Function(String ruta)? cargarRecurso})
    : _cargar = cargarRecurso ?? _desdeRecursos;

  final DatosDemo _datos;

  /// Lee las PNG de `assets/graficas_demo/` (las pruebas pueden pasar otra fuente).
  final Future<Uint8List> Function(String ruta) _cargar;

  static Future<Uint8List> _desdeRecursos(String ruta) async => (await rootBundle.load(ruta)).buffer.asUint8List();

  UsuarioDemo _admin() {
    final u = _datos.usuarioDeSesion();
    if (u.rol != RolUsuario.admin) {
      throw DatosDemo.error(TipoError.rolInsuficiente, 403, 'Se requiere rol de administrador');
    }
    return u;
  }

  /// "Daniela Demo" → "D***** D***"; "demo@kaizen.test" → "d***@kaizen.test".
  static String enmascararNombre(String nombre) =>
      nombre.split(' ').map((p) => p.isEmpty ? p : '${p[0]}${'*' * (p.length - 1)}').join(' ');
  static String enmascararCorreo(String correo) {
    final i = correo.indexOf('@');
    return i <= 0 ? '***' : '${correo[0]}***${correo.substring(i)}';
  }

  UsuarioAdmin _vista(UsuarioDemo u) => UsuarioAdmin(
    id: u.id,
    region: u.region,
    pais: u.pais,
    rol: u.rol,
    fechaRegistro: u.fechaRegistro,
    nombreMascara: enmascararNombre(u.nombre),
    emailMascara: enmascararCorreo(u.email),
    bloqueado: u.bloqueadoHasta?.isAfter(_datos.ahora) ?? false,
    consienteSenales: u.consentimientoSenales,
    suspendido: u.suspendido,
    suspendidoEn: u.suspendidoEn,
    suspensionMotivo: u.suspensionMotivo,
  );

  @override
  Future<Result<Pagina<UsuarioAdmin>>> usuarios(FiltroUsuarios f) => _datos.ejecutar(() {
    _admin();
    final correo = f.email?.trim().toLowerCase();
    final todos =
        _datos.usuarios.values
            .where(
              (u) =>
                  (f.region == null || u.region == f.region) &&
                  (f.rol == null || u.rol == f.rol) &&
                  (f.suspendido == null || u.suspendido == f.suspendido) &&
                  (correo == null || correo.isEmpty || u.email == correo), // solo búsqueda exacta
            )
            .toList()
          ..sort((a, b) => a.fechaRegistro.compareTo(b.fechaRegistro));
    final porPagina = f.porPagina.clamp(1, 100);
    final inicio = (f.pagina - 1) * porPagina;
    return Pagina(
      elementos: [for (final u in todos.skip(inicio).take(porPagina)) _vista(u)],
      pagina: f.pagina,
      porPagina: porPagina,
      total: todos.length,
    );
  });

  @override
  Future<Result<UsuarioAdmin>> cambiarSuspension(String id, {required bool suspendido, String? motivo}) =>
      _datos.ejecutar(() {
        final admin = _admin();
        final u = _datos.usuarios[id];
        if (u == null) {
          throw DatosDemo.noEncontrado();
        }
        if (u.id == admin.id || u.rol == RolUsuario.admin) {
          throw DatosDemo.error(TipoError.rolInsuficiente, 403, 'No se puede suspender a un administrador');
        }
        if (suspendido && Validadores.motivoSuspension(motivo) != null) {
          throw DatosDemo.validacion({'motivo': 'De 3 a 200 caracteres'});
        }
        u
          ..suspendido = suspendido
          ..suspendidoEn = suspendido ? _datos.ahora : null
          ..suspensionMotivo = suspendido ? motivo!.trim() : null;
        if (suspendido) {
          _datos.revocarSesiones(u.id);
        }
        return _vista(u);
      });

  @override
  Future<Result<MetricasAdmin>> metricas() => _datos.ejecutar(() {
    _admin();
    final regiones = {for (final u in _datos.usuarios.values) u.region};
    // Como la API: usuarios activos, variación y cumplimiento salen de la analítica (`null` si no responde).
    final resumen = _datos.analiticaDisponible ? PanelAnalitica.fromJson(analiticaDemo(_datos.ahora)).resumen : null;
    return MetricasAdmin(
      resumen: ResumenMetricas(
        usuariosActivos: resumen?.usuariosActivos,
        variacion: resumen?.variacion,
        cumplimientoGlobal: resumen?.cumplimientoGlobal,
        categoriasActivas: _datos.categorias.where((c) => c.activa).length,
      ),
      porRegion: [
        for (final r in regiones)
          MetricaRegion(
            region: r,
            categoria: 'Ejercicio',
            usuarios: _datos.usuarios.values.where((u) => u.region == r).length,
            habitos: _datos.habitos.values.where((h) => _datos.usuarios[h.usuarioId]?.region == r).length,
            rachaPromedio: 6.5,
          ),
      ],
    );
  });

  @override
  Future<Result<List<Categoria>>> categorias() => _datos.ejecutar(() {
    _admin();
    return List.of(_datos.categorias)..sort((a, b) => a.nombre.compareTo(b.nombre));
  });

  void _nombreUnico(String nombre, {String? exceptoId}) {
    if (Validadores.nombreCategoria(nombre) != null) {
      throw DatosDemo.validacion({'nombre': 'De 2 a 40 caracteres'});
    }
    final n = nombre.trim().toLowerCase();
    if (_datos.categorias.any((c) => c.id != exceptoId && c.nombre.toLowerCase() == n)) {
      throw DatosDemo.error(TipoError.nombreDuplicado, 409, 'Ya existe una categoría con ese nombre');
    }
  }

  @override
  Future<Result<Categoria>> crearCategoria(String nombre) => _datos.ejecutar(() {
    _admin();
    _nombreUnico(nombre);
    final c = Categoria(id: 'cat-${_datos.nuevoId()}', nombre: nombre.trim());
    _datos.categorias.add(c);
    return c;
  });

  @override
  Future<Result<Categoria>> actualizarCategoria(String id, {String? nombre, bool? activa}) => _datos.ejecutar(() {
    _admin();
    final i = _datos.categorias.indexWhere((c) => c.id == id);
    if (i < 0) {
      throw DatosDemo.noEncontrado();
    }
    if (nombre != null) {
      _nombreUnico(nombre, exceptoId: id);
    }
    final c = _datos.categorias[i].copyWith(nombre: nombre?.trim(), activa: activa);
    _datos.categorias[i] = c;
    return c;
  });

  @override
  Future<Result<Subcategoria>> actualizarSubcategoria(String id, {String? nombre, bool? activa}) => _datos.ejecutar(() {
    _admin();
    for (final (i, c) in _datos.categorias.indexed) {
      final j = c.subcategorias.indexWhere((s) => s.id == id);
      if (j < 0) {
        continue;
      }
      final sub = c.subcategorias[j].copyWith(activa: activa);
      _datos.categorias[i] = Categoria(
        id: c.id,
        clave: c.clave,
        nombre: c.nombre,
        color: c.color,
        icono: c.icono,
        activa: c.activa,
        subcategorias: [...c.subcategorias]..[j] = sub,
      );
      return sub;
    }
    throw DatosDemo.noEncontrado();
  });

  @override
  Future<Result<PanelAnalitica>> analitica() => _datos.ejecutar(() {
    _admin();
    if (!_datos.analiticaDisponible) {
      throw DatosDemo.error(TipoError.analiticaNoDisponible, 503, 'La analítica no está disponible');
    }
    return PanelAnalitica.fromJson(analiticaDemo(_datos.ahora));
  });

  /// Las PNG de `assets/graficas_demo/` son las del Matplotlib del backend (`kaizen.reportes.graficas.png`) con los
  /// mismos datos de [analiticaDemo]; se regeneran con `tool/exportar_analitica_demo.dart` (ver el doc. del Paso 17).
  @override
  Future<Result<Uint8List>> grafica(String codigo) async {
    final permiso = await _datos.ejecutar(() {
      _admin();
      if (!_datos.analiticaDisponible) {
        throw DatosDemo.error(TipoError.analiticaNoDisponible, 503, 'La analítica no está disponible');
      }
      if (!RegExp(r'^I[1-8]$').hasMatch(codigo)) {
        throw DatosDemo.noEncontrado();
      }
    });
    if (permiso case Fallo(:final error)) {
      return Result.fallo(error);
    }
    try {
      return Result.exito(await _cargar('assets/graficas_demo/$codigo.png'));
    } on Object {
      return const Result.fallo(ErrorApp(TipoError.noEncontrado));
    }
  }

  @override
  Future<Result<EstadoCluster>> cluster() => _datos.ejecutar(() {
    _admin();
    if (!_datos.clusterDisponible) {
      throw DatosDemo.error(TipoError.servicioNoDisponible, 503, 'El estado del clúster no está disponible');
    }
    return EstadoCluster.fromJson(clusterDemo(_datos.ahora));
  });
}
