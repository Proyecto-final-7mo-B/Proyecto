import '../../../domain/models/laboratorio.dart';
import '../../../utils/result.dart';
import '../../services/base_local/almacen_local.dart';
import '../cache.dart';
import 'senales_repository.dart';

/// Señales con copia local (tabla `senales`): sin conexión se ven las últimas que se leyeron.
///
/// Guardar **exige servidor** (como crear un hábito): la señal es opcional, se reemplaza el mismo día y el contrato
/// solo reintenta lecturas y check-ins (§8, regla 3). Si llega, también se guarda en la copia local.
class SenalesRepositoryLocal implements SenalesRepository {
  SenalesRepositoryLocal({required this.remoto, required this.almacen, this.reportar});

  final SenalesRepository remoto;
  final AlmacenLocal almacen;
  final ReportarRed? reportar;

  @override
  Future<Result<Senal>> guardar(Senal senal) async {
    final r = await escribirEnServidor(() => remoto.guardar(senal), reportar);
    if (r case Exito(:final valor)) {
      await almacen.guardarSenales([valor]);
    }
    return r;
  }

  @override
  Future<Result<List<Senal>>> listar({required DateTime desde, required DateTime hasta}) => leerConCache(
    remoto: () => remoto.listar(desde: desde, hasta: hasta),
    guardar: almacen.guardarSenales,
    local: () async => await almacen.haySenalesGuardadas() ? almacen.senales(desde: desde, hasta: hasta) : null,
    reportar: reportar,
  );
}
