import 'package:flutter/foundation.dart';

import '../../../data/repositories/habitos/habitos_repository.dart';
import '../../../data/repositories/progreso/progreso_repository.dart';
import '../../../data/services/api/errores_api.dart';
import '../../../domain/models/evidencia.dart';
import '../../../domain/models/habito.dart';
import '../../../domain/models/progreso.dart';
import '../../../utils/avisos_seguros.dart';
import '../../../utils/command.dart';
import '../../../utils/fechas.dart';
import '../../../utils/reloj.dart';
import '../../../utils/result.dart';

/// Cómo fue la semana, para el encabezado de "Mi semana".
enum CalificacionSemana { solida, buenRitmo, retomar, sinDatos }

/// Un hábito en "Por hábito": su % del periodo y su zona según la evidencia (de `GET /habitos`).
typedef HabitoEnPeriodo = ({String habitoId, String nombre, double? cumplimiento, ZonaEvidencia? zona});

/// `/progreso` (bosquejo 05) y `/progreso/semana` ("Mi semana", bosquejo móvil 09) (Paso 15, contrato §6.7).
///
/// - **Periodo:** semana (lunes a domingo), mes o año, siempre hasta hoy. Cada periodo se pide una vez y se recuerda
///   mientras la pantalla está abierta.
/// - Los días que todavía no llegan vienen con `cumplimiento: null` y la gráfica no los dibuja; la variación y el
///   crecimiento de metas pueden ser `null` (sin con qué comparar) y entonces no se muestran.
class ProgresoViewModel extends ChangeNotifier with AvisosSeguros {
  ProgresoViewModel({
    required ProgresoRepository progreso,
    required HabitosRepository habitos,
    Reloj reloj = relojDelSistema,
    Periodo periodoInicial = Periodo.semana,
  }) : _repoProgreso = progreso,
       _repoHabitos = habitos,
       _relojProgreso = reloj,
       _periodo = periodoInicial {
    cargar = Command0<void>(_cargar);
  }

  final ProgresoRepository _repoProgreso;
  final HabitosRepository _repoHabitos;
  final Reloj _relojProgreso;

  late final Command0<void> cargar;

  /// Umbrales de "Mi semana": los mismos de la Escalera (documento 02): 85 % o más es una semana sólida; de 50 % a
  /// 85 %, buen ritmo; menos de 50 %, para retomar.
  static const double umbralSolida = 85;
  static const double umbralBuenRitmo = 50;

  Periodo _periodo;
  final Map<Periodo, Progreso> _datos = {};
  List<Habito> _habitos = const [];
  bool _cargandoPeriodo = false;

  DateTime get hoy => Fechas.soloFecha(_relojProgreso());
  Periodo get periodo => _periodo;
  Progreso? get progreso => _datos[_periodo];
  bool get cargandoPeriodo => _cargandoPeriodo;

  Future<Result<void>> _cargar() async {
    final r = await Future.wait<Result<Object?>>([
      _repoProgreso.obtener(_periodo, fecha: hoy),
      _repoHabitos.listar(fecha: hoy),
    ]);
    if (r[0] case Fallo(:final error)) {
      return Result.fallo(error);
    }
    _datos[_periodo] = r[0].valorONulo! as Progreso;
    // Los hábitos solo agregan la zona y la mejor racha: si fallan, la pantalla funciona sin ellas.
    _habitos = ((r[1].valorONulo as List<Habito>?) ?? const <Habito>[]).where((h) => h.activo).toList();
    notifyListeners();
    return const Result.exito(null);
  }

  ErrorApp? _errorPeriodo;

  /// Error al cambiar de periodo (el de la carga inicial está en [cargar]).
  ErrorApp? get errorPeriodo => _errorPeriodo;

  /// Cambia de periodo; si ya se pidió, se muestra al momento.
  Future<void> elegirPeriodo(Periodo p) async {
    if (p == _periodo) {
      return;
    }
    _periodo = p;
    _errorPeriodo = null;
    notifyListeners();
    if (!_datos.containsKey(p)) {
      await _pedir(p);
    }
  }

  Future<void> reintentarPeriodo() => _pedir(_periodo);

  Future<void> _pedir(Periodo p) async {
    _cargandoPeriodo = true;
    _errorPeriodo = null;
    notifyListeners();
    final r = await _repoProgreso.obtener(p, fecha: hoy);
    _cargandoPeriodo = false;
    switch (r) {
      case Exito(:final valor):
        _datos[p] = valor;
      case Fallo(:final error):
        _errorPeriodo = error;
    }
    notifyListeners();
  }

  // ───────────────────────── Lo que se muestra ─────────────────────────

  /// Cumplimiento de cada día del periodo, en orden; `null` en los que no llegan o sin nada programado.
  List<double?> get cumplimientoDiario => [for (final d in progreso?.porDia ?? const <ProgresoDia>[]) d.cumplimiento];

  /// La racha más larga entre las categorías.
  MejorRacha? get mejorRacha =>
      progreso?.mejoresRachas.fold<MejorRacha?>(null, (m, r) => m == null || r.rachaMaxima > m.rachaMaxima ? r : m);

  /// El hábito con la racha actual más larga (para "Mejor racha: Leer, 34").
  Habito? get habitoConMejorRacha =>
      _habitos.fold<Habito?>(null, (m, h) => m == null || h.racha.actual > m.racha.actual ? h : m);

  /// Cada hábito activo con su % del periodo y su zona, por prioridad y después por nombre.
  List<HabitoEnPeriodo> get porHabito {
    final zonas = {for (final h in _habitos) h.id: h.evaluacion?.zona};
    final orden = {for (final h in _habitos) h.id: (h.prioridad, h.nombre.toLowerCase())};
    final lista = [
      for (final p in progreso?.porHabito ?? const <ProgresoHabito>[])
        (habitoId: p.habitoId, nombre: p.nombre, cumplimiento: p.cumplimiento, zona: zonas[p.habitoId]),
    ];
    lista.sort((a, b) {
      final x = orden[a.habitoId] ?? (9, a.nombre.toLowerCase());
      final y = orden[b.habitoId] ?? (9, b.nombre.toLowerCase());
      final p = x.$1.compareTo(y.$1);
      return p != 0 ? p : x.$2.compareTo(y.$2);
    });
    return lista;
  }

  /// "Semana sólida", "Vas a buen ritmo", "Semana para retomar" o sin datos.
  CalificacionSemana get calificacion {
    final c = progreso?.cumplimiento;
    if (c == null) {
      return CalificacionSemana.sinDatos;
    }
    return c >= umbralSolida
        ? CalificacionSemana.solida
        : c >= umbralBuenRitmo
        ? CalificacionSemana.buenRitmo
        : CalificacionSemana.retomar;
  }

  @override
  void dispose() {
    cargar.dispose();
    super.dispose();
  }
}
