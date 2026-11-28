import '../../../domain/models/laboratorio.dart';
import '../../../utils/result.dart';
import '../../services/base_local/almacen_local.dart';
import '../cache.dart';
import 'laboratorio_repository.dart';

/// Perspectivas con copia local (tabla `marcas`, JSON por semana).
///
/// - Sin conexión se ve la copia de esa semana (o la más reciente si no se pidió una).
/// - Con la analítica caída (503), el repositorio regresa el error y [guardadas] da la copia: la pantalla avisa que es
///   lo último guardado (contrato §3).
class LaboratorioRepositoryLocal implements LaboratorioRepository {
  LaboratorioRepositoryLocal({required this.remoto, required this.almacen, this.reportar});

  static const String prefijo = 'perspectivas:';
  static const String claveUltima = 'perspectivas_ultima';

  final LaboratorioRepository remoto;
  final AlmacenLocal almacen;
  final ReportarRed? reportar;

  @override
  Future<Result<Perspectivas>> perspectivas({String? semana}) => leerConCache<Perspectivas>(
    remoto: () => remoto.perspectivas(semana: semana),
    guardar: _guardar,
    local: () => guardadas(semana: semana),
    reportar: reportar,
  );

  Future<void> _guardar(Perspectivas p) async {
    await almacen.guardarJson('$prefijo${p.semana}', p.toJson());
    final ultima = await almacen.leerJson(claveUltima) as String?;
    // Las semanas ISO (`2026-W47`) se ordenan como texto.
    if (ultima == null || p.semana.compareTo(ultima) >= 0) {
      await almacen.guardarJson(claveUltima, p.semana);
    }
  }

  @override
  Future<Perspectivas?> guardadas({String? semana}) async {
    final laSemana = semana ?? await almacen.leerJson(claveUltima) as String?;
    if (laSemana == null) {
      return null;
    }
    final json = await almacen.leerJson('$prefijo$laSemana');
    return json == null ? null : Perspectivas.fromJson(json as Map<String, dynamic>);
  }
}
