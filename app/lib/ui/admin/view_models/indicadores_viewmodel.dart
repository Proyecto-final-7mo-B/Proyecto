import 'package:flutter/foundation.dart';

import '../../../data/repositories/admin/admin_repository.dart';
import '../../../domain/models/analitica.dart';
import '../../../utils/command.dart';
import '../../../utils/result.dart';

/// `/admin/indicadores` (Paso 17, bosquejo 10; solo escritorio y web): los indicadores I1–I8 que calcula el ETL del
/// HomeLab (`GET /admin/analitica`, contrato v1.8). Si la analítica no responde (503), la pantalla lo dice y deja
/// reintentar; el resto del panel sigue funcionando.
class IndicadoresViewModel extends ChangeNotifier {
  IndicadoresViewModel({required AdminRepository admin}) : _repo = admin {
    cargar = Command0<PanelAnalitica>(_cargar);
  }

  final AdminRepository _repo;
  late final Command0<PanelAnalitica> cargar;

  PanelAnalitica? _analitica;
  PanelAnalitica? get analitica => _analitica;

  /// Los indicadores en orden (I1…I8).
  List<IndicadorAnalitica> get indicadores =>
      [...?_analitica?.indicadores]..sort((a, b) => a.codigo.compareTo(b.codigo));

  Future<Result<PanelAnalitica>> _cargar() async {
    final r = await _repo.analitica();
    if (r case Exito(:final valor)) {
      _analitica = valor;
      notifyListeners();
    }
    return r;
  }
}
