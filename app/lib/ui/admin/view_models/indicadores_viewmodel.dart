import 'package:flutter/foundation.dart';

import '../../../data/repositories/admin/admin_repository.dart';
import '../../../domain/models/analitica.dart';
import '../../../utils/command.dart';
import '../../../utils/result.dart';

/// `/admin/indicadores` (Paso 17, bosquejo 10; solo escritorio y web): los indicadores I1–I8 que calcula el ETL del
/// HomeLab (`GET /admin/analitica`, contrato v1.8). Si la analítica no responde (503), la pantalla lo dice y deja
/// reintentar; el resto del panel sigue funcionando.
///
/// Cada indicador se ve de dos formas ([vista]): con las gráficas de la app (Flutter, con los datos del panel) o con la
/// **gráfica de Matplotlib** que dibuja el servidor con las mismas clases del ETL (`GET /admin/analitica/graficas/{I…}`,
/// v1.11). Las PNG se piden una sola vez por carga.
class IndicadoresViewModel extends ChangeNotifier {
  IndicadoresViewModel({required AdminRepository admin}) : _repo = admin {
    cargar = Command0<PanelAnalitica>(_cargar);
  }

  final AdminRepository _repo;
  late final Command0<PanelAnalitica> cargar;

  PanelAnalitica? _analitica;
  PanelAnalitica? get analitica => _analitica;

  VistaGraficas _vista = VistaGraficas.app;
  VistaGraficas get vista => _vista;

  void elegirVista(VistaGraficas vista) {
    if (vista == _vista) {
      return;
    }
    _vista = vista;
    notifyListeners();
  }

  final Map<String, Future<Result<Uint8List>>> _imagenes = {};

  /// La PNG de Matplotlib de [codigo]; se pide una vez (si falla, se vuelve a pedir la siguiente vez).
  Future<Result<Uint8List>> imagen(String codigo) => _imagenes.putIfAbsent(codigo, () async {
    final r = await _repo.grafica(codigo);
    if (!r.esExito) {
      _imagenes.removeWhere((k, _) => k == codigo);
    }
    return r;
  });

  /// Los indicadores en orden (I1…I8).
  List<IndicadorAnalitica> get indicadores =>
      [...?_analitica?.indicadores]..sort((a, b) => a.codigo.compareTo(b.codigo));

  Future<Result<PanelAnalitica>> _cargar() async {
    final r = await _repo.analitica();
    if (r case Exito(:final valor)) {
      _analitica = valor;
      _imagenes.clear(); // pueden ser de otra corrida del ETL
      notifyListeners();
    }
    return r;
  }
}

/// Cómo se ven los indicadores.
enum VistaGraficas {
  /// Dibujadas por la app (fl_chart y widgets propios) con las series del panel.
  app,

  /// Las PNG de Matplotlib que dibuja el servidor (las del reporte técnico).
  matplotlib,
}
