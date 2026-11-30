import '../../../domain/models/capsula.dart';
import '../../../utils/result.dart';

abstract interface class CapsulasRepository {
  /// `POST /capsulas`. La foto nunca se sube: a la API solo va `tiene_foto`.
  ///
  /// [rutaFoto] es la foto en la carpeta privada del teléfono: la capa local la guarda en la base del dispositivo
  /// junto al id de la cápsula; la API y el *fake* la ignoran.
  Future<Result<Capsula>> crear(NuevaCapsula nueva, {String? rutaFoto});

  /// `GET /capsulas?estado=`. Nunca trae el mensaje.
  Future<Result<List<Capsula>>> listar({EstadoCapsula? estado});

  /// `POST /capsulas/{id}/abrir`. 409 `capsula-sellada` si la racha no alcanza el objetivo.
  Future<Result<CapsulaAbierta>> abrir(String id);

  /// La ruta de la foto de la cápsula [id] en este dispositivo (solo la capa local la sabe).
  Future<String?> foto(String id);
}
