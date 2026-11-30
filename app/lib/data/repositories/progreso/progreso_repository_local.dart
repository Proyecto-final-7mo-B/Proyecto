import '../../../domain/models/progreso.dart';
import '../../../utils/fechas.dart';
import '../../../utils/result.dart';
import '../../services/base_local/almacen_local.dart';
import '../cache.dart';
import 'progreso_repository.dart';

/// Progreso con copia local (Paso 15): la última respuesta de cada periodo se guarda como JSON en `marcas`
/// (`progreso:semana`, `progreso:mes`, `progreso:anio`). Sin red se ve esa copia —la de la misma fecha si la hay; si
/// no, la última que se guardó— y la pantalla muestra el aviso "Sin conexión" de siempre.
class ProgresoRepositoryLocal implements ProgresoRepository {
  ProgresoRepositoryLocal({required this.remoto, required this.almacen, this.reportar});

  static const String prefijo = 'progreso:';

  final ProgresoRepository remoto;
  final AlmacenLocal almacen;
  final ReportarRed? reportar;

  @override
  Future<Result<Progreso>> obtener(Periodo periodo, {required DateTime fecha}) => leerConCache<Progreso>(
    remoto: () => remoto.obtener(periodo, fecha: fecha),
    guardar: (p) => almacen.guardarJson('$prefijo${periodo.name}', {'fecha': Fechas.iso(fecha), 'datos': p.toJson()}),
    local: () async {
      final json = await almacen.leerJson('$prefijo${periodo.name}') as Map<String, dynamic>?;
      return json == null ? null : Progreso.fromJson(json['datos'] as Map<String, dynamic>);
    },
    reportar: reportar,
  );
}
