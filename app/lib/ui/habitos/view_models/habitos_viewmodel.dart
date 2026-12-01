import 'package:flutter/foundation.dart';

import '../../../data/repositories/capsulas/capsulas_repository.dart';
import '../../../data/repositories/habitos/habitos_repository.dart';
import '../../../domain/models/capsula.dart';
import '../../../domain/models/habito.dart';
import '../../../utils/avisos_seguros.dart';
import '../../../utils/command.dart';
import '../../../utils/fechas.dart';
import '../../../utils/reloj.dart';
import '../../../utils/result.dart';

/// `/habitos`: los hábitos activos, por prioridad y después por nombre. Desde la v1.9 la app ya no archiva (elimina),
/// así que no hay vista de archivados.
class HabitosViewModel extends ChangeNotifier with AvisosSeguros {
  HabitosViewModel({
    required HabitosRepository habitos,
    required CapsulasRepository capsulas,
    Reloj reloj = relojDelSistema,
  }) : _repoHabitos = habitos,
       _repoCapsulas = capsulas,
       _relojLista = reloj {
    cargar = Command0<void>(_cargar);
  }

  final HabitosRepository _repoHabitos;
  final CapsulasRepository _repoCapsulas;
  final Reloj _relojLista;

  late final Command0<void> cargar;

  List<Habito> _todos = const [];
  Set<String> _conCapsula = const {};
  bool _cargado = false;

  bool get cargado => _cargado;

  List<Habito> get activos => _todos.where((h) => h.activo).toList();

  /// Lo que muestra la lista.
  List<Habito> get visibles => activos;

  bool tieneCapsula(String habitoId) => _conCapsula.contains(habitoId);

  Future<Result<void>> _cargar() async {
    final resultados = await Future.wait<Result<Object?>>([
      _repoHabitos.listar(fecha: Fechas.soloFecha(_relojLista())),
      _repoCapsulas.listar(estado: EstadoCapsula.sellada),
    ]);
    switch (resultados[0]) {
      case Fallo(:final error):
        return Result.fallo(error);
      case Exito(:final valor):
        // Por prioridad y después por nombre, igual que la API (doc. 07 de la investigación).
        _todos = List.of(valor! as List<Habito>)
          ..sort((a, b) {
            final p = a.prioridad.compareTo(b.prioridad);
            return p != 0 ? p : a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
          });
    }
    final capsulas = resultados[1].valorONulo as List<Capsula>?;
    _conCapsula = {for (final c in capsulas ?? const <Capsula>[]) c.habitoId};
    _cargado = true;
    notifyListeners();
    return const Result.exito(null);
  }

  @override
  void dispose() {
    cargar.dispose();
    super.dispose();
  }
}
