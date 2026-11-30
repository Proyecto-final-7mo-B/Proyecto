import '../../../domain/models/registro.dart';
import '../../../utils/result.dart';

/// Check-ins. Los dos métodos son idempotentes: reenviar el mismo `id` no duplica.
abstract interface class RegistrosRepository {
  /// `POST /registros`.
  Future<Result<ResultadoCheckin>> registrar(NuevoRegistro registro);

  /// Desmarcar (v1.9): `DELETE /habitos/{habito_id}/registros/{id}` con un [NuevoRegistro.deshacer]. Borra el
  /// check-in y el día vuelve a estar pendiente; responde la racha vigente. Idempotente: si ya no existe, igual 200.
  Future<Result<ResultadoCheckin>> deshacer(NuevoRegistro registro);

  /// `POST /registros/lote` (hasta 100, para la cola sin conexión; v1.9: también elementos `deshacer`).
  Future<Result<ResultadoLote>> registrarLote(List<NuevoRegistro> registros);
}
