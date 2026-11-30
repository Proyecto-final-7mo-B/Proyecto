import 'dart:typed_data';

import '../../../domain/models/admin.dart';
import '../../../domain/models/analitica.dart';
import '../../../domain/models/categoria.dart';
import '../../../utils/result.dart';

/// Panel de administración (solo rol admin, escritorio y web). La API y la base vuelven a verificar el rol.
abstract interface class AdminRepository {
  /// `GET /admin/usuarios` (paginado, datos enmascarados).
  Future<Result<Pagina<UsuarioAdmin>>> usuarios(FiltroUsuarios filtro);

  /// `PATCH /admin/usuarios/{id}`: suspender exige motivo de 3–200 caracteres.
  Future<Result<UsuarioAdmin>> cambiarSuspension(String id, {required bool suspendido, String? motivo});

  /// `GET /admin/metricas`.
  Future<Result<MetricasAdmin>> metricas();

  /// `GET /admin/categorias` (incluye las inactivas).
  Future<Result<List<Categoria>>> categorias();

  /// `POST /admin/categorias`.
  Future<Result<Categoria>> crearCategoria(String nombre);

  /// `PATCH /admin/categorias/{id}`.
  Future<Result<Categoria>> actualizarCategoria(String id, {String? nombre, bool? activa});

  /// `PATCH /admin/subcategorias/{id}`: activar o desactivar una subcategoría (o renombrarla).
  Future<Result<Subcategoria>> actualizarSubcategoria(String id, {String? nombre, bool? activa});

  /// `GET /admin/analitica` (v1.8): resumen, indicadores I1–I8 y la última corrida del ETL. 503
  /// `analitica-no-disponible` si MongoDB no responde o el ETL aún no ha corrido.
  Future<Result<PanelAnalitica>> analitica();

  /// `GET /admin/cluster` (v1.10): el estado de Patroni, sin IPs. 503 `servicio-no-disponible` mientras no se pueda
  /// consultar: el panel oculta la tarjeta.
  Future<Result<EstadoCluster>> cluster();

  /// `GET /admin/analitica/graficas/{codigo}` (v1.11): la gráfica de Matplotlib del indicador (I1–I8) como PNG, dibujada
  /// en el servidor con las mismas clases del ETL. 404 si no hay ese indicador; 503 sin analítica.
  Future<Result<Uint8List>> grafica(String codigo);
}
