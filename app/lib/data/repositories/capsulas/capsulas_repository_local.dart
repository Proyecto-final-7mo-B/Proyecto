import '../../../domain/models/capsula.dart';
import '../../../utils/result.dart';
import '../../services/base_local/almacen_local.dart';
import '../../services/fotos/servicio_fotos.dart';
import '../cache.dart';
import 'capsulas_repository.dart';

/// Cápsulas con copia local (Paso 14).
///
/// - **Lista:** se guarda completa (sin el mensaje: la API nunca lo manda en la lista) en `marcas`; sin conexión se ve
///   la copia, filtrada por estado.
/// - **Sellar y abrir exigen servidor**: el mensaje se cifra en la API y nunca se guarda en el dispositivo
///   (diseño §7), así que no se encolan.
/// - **Foto:** nunca viaja. Al sellar, la foto pendiente toma el id de la cápsula (`capsulas/<id>.jpg` en la carpeta
///   privada) y su ruta se guarda en la tabla `capsulas`. Si la base local se borró (al cerrar sesión), se busca por
///   el id.
class CapsulasRepositoryLocal implements CapsulasRepository {
  CapsulasRepositoryLocal({required this.remoto, required this.almacen, required this.fotos, this.reportar});

  static const String clave = 'capsulas';

  final CapsulasRepository remoto;
  final AlmacenLocal almacen;
  final ServicioFotos fotos;
  final ReportarRed? reportar;

  @override
  Future<Result<List<Capsula>>> listar({EstadoCapsula? estado}) =>
      leerConCache<List<Capsula>>(
        // Siempre se pide la lista completa: así la copia sirve para cualquier filtro.
        remoto: () => remoto.listar(),
        guardar: _guardar,
        local: _guardadas,
        reportar: reportar,
      ).then(
        (r) => r.mapear(
          (lista) => [
            for (final c in lista)
              if (estado == null || c.estado == estado) c,
          ],
        ),
      );

  Future<void> _guardar(List<Capsula> lista) => almacen.guardarJson(clave, [for (final c in lista) c.toJson()]);

  Future<List<Capsula>?> _guardadas() async {
    final json = await almacen.leerJson(clave) as List<dynamic>?;
    return json?.map((c) => Capsula.fromJson(c as Map<String, dynamic>)).toList();
  }

  /// Cambia una cápsula en la copia (o la agrega) sin pedir la lista otra vez.
  Future<void> _actualizarCopia(Capsula c) async {
    final lista = await _guardadas();
    if (lista == null) {
      return;
    }
    final i = lista.indexWhere((x) => x.id == c.id);
    i < 0 ? lista.add(c) : lista[i] = c;
    await _guardar(lista);
  }

  @override
  Future<Result<Capsula>> crear(NuevaCapsula nueva, {String? rutaFoto}) async {
    final r = await escribirEnServidor(() => remoto.crear(nueva), reportar);
    if (r case Exito(:final valor)) {
      await _actualizarCopia(valor);
      if (rutaFoto != null) {
        await almacen.guardarFotoCapsula(valor, await fotos.asignar(rutaFoto, valor.id));
      }
    }
    return r;
  }

  @override
  Future<Result<CapsulaAbierta>> abrir(String id) async {
    final r = await escribirEnServidor(() => remoto.abrir(id), reportar);
    if (r case Exito(:final valor)) {
      await almacen.marcarCapsulaAbierta(id);
      final c = (await _guardadas())?.where((x) => x.id == id).firstOrNull;
      if (c != null) {
        await _actualizarCopia(c.abierta(valor.abiertaEn));
      }
    }
    return r;
  }

  @override
  Future<String?> foto(String id) async => await almacen.fotoCapsula(id) ?? await fotos.buscar(id);
}
