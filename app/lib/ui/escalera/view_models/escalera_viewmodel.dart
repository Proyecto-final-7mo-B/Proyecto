import 'package:flutter/foundation.dart';

import '../../../data/repositories/escalera/escalera_repository.dart';
import '../../../data/repositories/habitos/habitos_repository.dart';
import '../../../data/services/api/errores_api.dart';
import '../../../domain/models/categoria.dart';
import '../../../domain/models/escalera.dart';
import '../../../domain/models/evidencia.dart';
import '../../../domain/models/habito.dart';
import '../../../utils/avisos_seguros.dart';
import '../../../utils/command.dart';
import '../../../utils/fechas.dart';
import '../../../utils/reloj.dart';
import '../../../utils/result.dart';
import '../../habitos/view_models/estadisticas_habito.dart';

/// Un escalón del dibujo: alcanzado, el actual ("Aquí vas") o proyectado (aún no existe en la base).
enum EstadoEscalon { alcanzado, actual, proyectado }

typedef Escalon = ({int nivel, double meta, EstadoEscalon estado});

/// Lo que dice la Escalera del hábito (doc. 02 de la investigación).
enum SituacionEscalera {
  /// La Escalera está apagada en este hábito: la meta no cambia.
  apagada,

  /// Debajo del óptimo: puede subir (con la banda de lo recomendado).
  subiendo,

  /// Sin rango científico (finanzas, pantallas): +10 % por nivel, sin banda.
  sinReferencia,

  /// En el óptimo: ya no sube ("Ritmo ideal según la evidencia").
  ritmoIdeal,

  /// Arriba del óptimo sin pasar el máximo: no sube.
  arriba,

  /// Pasa del máximo: la Escalera propone bajar.
  excesiva,

  /// Un límite que se reduce (azúcar, alcohol, tabaco): la Escalera lo baja hacia lo recomendado.
  reduciendo,
}

/// `/escalera` y `/habitos/:id/escalera` (Paso 12, bosquejo 06): los niveles alcanzados y hasta 2 proyectados (como
/// la Escalera v2: +10 % al paso de la unidad sin pasar del óptimo), la banda de lo recomendado, "Aquí vas", el
/// micro-paso pendiente con su motivo (Aceptar / Mantener) y el historial.
///
/// Sin [habitoFijo] es la sección del riel: se elige el hábito (primero el que tiene un micro-paso pendiente).
class EscaleraViewModel extends ChangeNotifier with AvisosSeguros {
  EscaleraViewModel({
    required HabitosRepository habitos,
    required EscaleraRepository escalera,
    this.habitoFijo,
    Reloj reloj = relojDelSistema,
  }) : _repoHabitos = habitos,
       _repoEscalera = escalera,
       _relojEscalera = reloj {
    cargar = Command0<void>(_cargar);
    responder = Command1<RespuestaSugerencia, bool>(_responder);
  }

  final HabitosRepository _repoHabitos;
  final EscaleraRepository _repoEscalera;
  final Reloj _relojEscalera;

  /// `/habitos/:id/escalera`: el hábito ya está elegido.
  final String? habitoFijo;

  late final Command0<void> cargar;

  /// `true` = Aceptar, `false` = Mantener.
  late final Command1<RespuestaSugerencia, bool> responder;

  /// Cuántos niveles alcanzados se dibujan (los más recientes).
  static const int nivelesVisibles = 5;

  List<Habito> _habitos = const [];
  Set<String> _conPendiente = const {};
  Habito? _habito;
  EscaleraHabito? _escalera;

  /// Los hábitos activos para elegir (solo en la sección del riel): primero los que tienen un micro-paso pendiente.
  List<Habito> get habitos => _habitos;
  bool tienePendiente(String habitoId) => _conPendiente.contains(habitoId);
  Habito? get habito => _habito;
  EscaleraHabito? get escalera => _escalera;
  bool get cargada => _habito != null && _escalera != null;

  /// `true` si el usuario no tiene hábitos activos (sección del riel).
  bool get sinHabitos => habitoFijo == null && _habitos.isEmpty && cargar.resultado is Exito;

  Evaluacion? get _evaluacion => _habito?.evaluacion;

  SituacionEscalera get situacion {
    final e = _escalera;
    final ev = _evaluacion;
    if (e != null && !e.escaleraActiva) {
      return SituacionEscalera.apagada;
    }
    if (ev == null || !ev.tieneReferencia) {
      return SituacionEscalera.sinReferencia;
    }
    return switch (ev.zona) {
      ZonaEvidencia.excesivo => SituacionEscalera.excesiva,
      _ when ev.sentido == SentidoHabito.reducir =>
        ev.zona == ZonaEvidencia.optimo ? SituacionEscalera.ritmoIdeal : SituacionEscalera.reduciendo,
      ZonaEvidencia.optimo => SituacionEscalera.ritmoIdeal,
      ZonaEvidencia.alto => SituacionEscalera.arriba,
      _ => SituacionEscalera.subiendo,
    };
  }

  /// Niveles proyectados (como mucho 2), como "nivel 3 de 5" del detalle del hábito. Si hay una subida pendiente, el
  /// primero es su meta propuesta y el siguiente se proyecta desde ahí.
  List<double> get proyectados {
    final e = _escalera;
    final ev = _evaluacion;
    final sit = situacion;
    if (e == null || (sit != SituacionEscalera.subiendo && sit != SituacionEscalera.sinReferencia)) {
      return const [];
    }
    final techo = sit == SituacionEscalera.subiendo ? ev?.optimoHasta : null;
    final paso = ev?.paso ?? 0.01;
    final p = pendiente;
    if (p != null && p.tipo == TipoSugerencia.subir && p.metaPropuesta > e.metaActual) {
      return [
        p.metaPropuesta,
        ...EstadisticasHabito.proyeccionConEvidencia(p.metaPropuesta, paso: paso, techo: techo, cuantos: 1),
      ];
    }
    return EstadisticasHabito.proyeccionConEvidencia(e.metaActual, paso: paso, techo: techo, cuantos: 2);
  }

  /// Total de niveles ("nivel 3 de 5").
  int get totalNiveles => (_escalera?.nivelActual ?? 1) + proyectados.length;

  /// Los escalones a dibujar: los últimos [nivelesVisibles] alcanzados (el último es el actual) y los proyectados.
  List<Escalon> get escalones {
    final e = _escalera;
    if (e == null) {
      return const [];
    }
    final alcanzados = e.niveles.isEmpty
        ? [Nivel(nivel: e.nivelActual, meta: e.metaActual, desde: Fechas.soloFecha(_relojEscalera()))]
        : e.niveles;
    final visibles = alcanzados.length <= nivelesVisibles
        ? alcanzados
        : alcanzados.sublist(alcanzados.length - nivelesVisibles);
    return [
      // El actual es el último alcanzado (el que no tiene "hasta").
      for (final (i, n) in visibles.indexed)
        (
          nivel: n.nivel,
          meta: n.meta,
          estado: i == visibles.length - 1 ? EstadoEscalon.actual : EstadoEscalon.alcanzado,
        ),
      for (final (i, m) in proyectados.indexed)
        (nivel: visibles.last.nivel + i + 1, meta: m, estado: EstadoEscalon.proyectado),
    ];
  }

  /// La banda de lo recomendado (por sesión, en la unidad del hábito); `null` sin referencia.
  ({double desde, double hasta})? get banda {
    final ev = _evaluacion;
    if (ev == null || !ev.tieneReferencia || ev.optimoHasta == null) {
      return null;
    }
    return (desde: ev.optimoDesde ?? 0, hasta: ev.optimoHasta!);
  }

  /// El micro-paso pendiente, si la Escalera está encendida.
  SugerenciaPendiente? get pendiente => (_escalera?.escaleraActiva ?? false) ? _escalera?.sugerenciaPendiente : null;

  /// Lo que pasó, del más reciente al más viejo (el alta del hábito va al final, aparte).
  List<CambioEscalera> get historial => [...?_escalera?.historial]..sort((a, b) => b.fecha.compareTo(a.fecha));

  /// Cuándo empezó el nivel 1 (para "Hábito creado en nivel 1").
  DateTime? get inicio => _escalera?.niveles.firstOrNull?.desde ?? _habito?.fechaCreacion;

  /// Elige otro hábito (sección del riel).
  Future<void> elegir(String habitoId) async {
    if (habitoId == _habito?.id) {
      return;
    }
    final h = _habitos.where((x) => x.id == habitoId).firstOrNull;
    if (h == null) {
      return;
    }
    _habito = h;
    _escalera = null;
    notifyListeners();
    final r = await _repoHabitos.escalera(habitoId);
    if (_habito?.id == habitoId) {
      _escalera = r.valorONulo;
      notifyListeners();
    }
  }

  Future<Result<void>> _cargar() async {
    final hoy = Fechas.soloFecha(_relojEscalera());
    final fijo = habitoFijo;
    if (fijo != null) {
      final resultados = await Future.wait<Result<Object?>>([
        _repoHabitos.obtener(fijo, fecha: hoy),
        _repoHabitos.escalera(fijo),
      ]);
      for (final r in resultados) {
        if (r case Fallo(:final error)) {
          return Result.fallo(error);
        }
      }
      _habito = resultados[0].valorONulo as Habito?;
      _escalera = resultados[1].valorONulo as EscaleraHabito?;
      notifyListeners();
      return const Result.exito(null);
    }
    final resultados = await Future.wait<Result<Object?>>([
      _repoHabitos.listar(fecha: hoy),
      _repoEscalera.sugerencias(),
    ]);
    if (resultados[0] case Fallo(:final error)) {
      return Result.fallo(error);
    }
    final sugerencias = resultados[1].valorONulo as List<Sugerencia>? ?? const <Sugerencia>[];
    _conPendiente = {
      for (final s in sugerencias)
        if (s.estado == EstadoSugerencia.pendiente) s.habitoId,
    };
    final activos = (resultados[0].valorONulo! as List<Habito>).where((h) => h.activo).toList()
      ..sort((a, b) {
        final p = (tienePendiente(a.id) ? 0 : 1).compareTo(tienePendiente(b.id) ? 0 : 1);
        if (p != 0) {
          return p;
        }
        final q = a.prioridad.compareTo(b.prioridad);
        return q != 0 ? q : a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
      });
    final elegido = activos.where((h) => h.id == _habito?.id).firstOrNull ?? activos.firstOrNull;
    EscaleraHabito? escalera;
    if (elegido != null) {
      final r = await _repoHabitos.escalera(elegido.id);
      if (r case Fallo(:final error)) {
        // Sin cambiar lo que se ve: si esto era la copia (carga instantánea), el servidor elige después.
        return Result.fallo(error);
      }
      escalera = r.valorONulo;
    }
    _habitos = activos;
    _habito = elegido;
    _escalera = escalera;
    notifyListeners();
    return const Result.exito(null);
  }

  Future<Result<RespuestaSugerencia>> _responder(bool aceptar) async {
    final s = pendiente;
    if (s == null) {
      return const Result.fallo(ErrorApp(TipoError.noEncontrado));
    }
    final r = await _repoEscalera.responder(s.id, aceptar: aceptar);
    if (r is Exito || r.errorONulo?.tipo == TipoError.sugerenciaResuelta) {
      // Resuelta (o ya lo estaba): se recarga para ver el nivel, la meta y el historial nuevos.
      await _cargar();
    }
    return r;
  }

  @override
  void dispose() {
    cargar.dispose();
    responder.dispose();
    super.dispose();
  }
}
