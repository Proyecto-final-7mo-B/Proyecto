import '../../../domain/models/laboratorio.dart';
import '../../../utils/result.dart';

abstract interface class LaboratorioRepository {
  /// `GET /laboratorio/perspectivas?semana=`. Sin [semana], la última completa. 503 si la analítica no está.
  Future<Result<Perspectivas>> perspectivas({String? semana});

  /// La última respuesta guardada en el dispositivo (de [semana] o, sin ella, la más reciente), para mostrarla cuando
  /// la analítica no está disponible (503: "Laboratorio muestra lo último guardado", contrato §3). `null` si no hay
  /// copia local (la API y el *fake* sin la capa local no guardan nada).
  Future<Perspectivas?> guardadas({String? semana});
}
