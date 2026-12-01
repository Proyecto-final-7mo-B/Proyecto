import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../data/repositories/capsulas/capsulas_repository.dart';
import '../../../data/repositories/escalera/escalera_repository.dart';
import '../../../data/repositories/habitos/habitos_repository.dart';
import '../../../data/repositories/logros/logros_repository.dart';
import '../../../data/repositories/progreso/progreso_repository.dart';
import '../../../data/repositories/registros/registros_repository.dart';
import '../../../data/services/api/errores_api.dart';
import '../../../data/services/logros/novedades_logros.dart';
import '../../../domain/models/capsula.dart';
import '../../../domain/models/escalera.dart';
import '../../../domain/models/frecuencia.dart';
import '../../../domain/models/habito.dart';
import '../../../domain/models/logro.dart';
import '../../../domain/models/progreso.dart';
import '../../../domain/models/registro.dart';
import '../../../utils/avisos_seguros.dart';
import '../../../utils/command.dart';
import '../../../utils/fechas.dart';
import '../../../utils/hitos.dart';
import '../../../utils/intensidad.dart';
import '../../../utils/reloj.dart';
import '../../../utils/result.dart';
import '../consejos.dart';

/// Un hito de racha recién cruzado con un check-in (doc. 05): la pantalla muestra la celebración una vez.
typedef Celebracion = ({String habito, int hito});

/// Pantalla Hoy (bosquejo 02): los hábitos de hoy con su check-in de un toque, "N de M", la semana L–D, el calendario
/// del mes (escritorio), la sugerencia de la Escalera y las cápsulas selladas (reloj de arena en la fila).
///
/// Paso 9 (respaldo científico, docs. 05 y 07): pendientes arriba por prioridad y los hechos al final; celebración de
/// los hitos 7/30/66/100; los widgets del panel (meta semanal OMS, próximo hito, la semana por hábito y el consejo del
/// día) y el escudo del calendario en los días que el protector perdonó a algún hábito.
///
/// Solo los hábitos son indispensables: si falla la semana, el mes, el año, la sugerencia o las cápsulas, la pantalla
/// se muestra igual sin esa parte.
class HoyViewModel extends ChangeNotifier with AvisosSeguros {
  HoyViewModel({
    required HabitosRepository habitos,
    required RegistrosRepository registros,
    required ProgresoRepository progreso,
    required EscaleraRepository escalera,
    required CapsulasRepository capsulas,
    LogrosRepository? logros,
    NovedadesLogros? novedadesLogros,
    Reloj reloj = relojDelSistema,
    Uuid uuid = const Uuid(),
  }) : _repoLogros = logros,
       _novedades = novedadesLogros,
       _habitosRepo = habitos,
       _repoRegistros = registros,
       _repoProgreso = progreso,
       _repoEscalera = escalera,
       _repoCapsulas = capsulas,
       _relojHoy = reloj,
       _generadorId = uuid {
    cargar = Command0<void>(_cargar);
    responder = Command1<RespuestaSugerencia, bool>(_responder);
  }

  final HabitosRepository _habitosRepo;
  final RegistrosRepository _repoRegistros;
  final ProgresoRepository _repoProgreso;
  final EscaleraRepository _repoEscalera;
  final CapsulasRepository _repoCapsulas;
  final LogrosRepository? _repoLogros;
  final NovedadesLogros? _novedades;
  final Reloj _relojHoy;
  final Uuid _generadorId;

  late final Command0<void> cargar;

  /// Responde la sugerencia mostrada: `true` = Aceptar, `false` = Mantener.
  late final Command1<RespuestaSugerencia, bool> responder;

  List<Habito> _habitos = const [];
  Progreso? _semana;
  Progreso? _mes;
  Set<DateTime> _protegidos = const {};
  Sugerencia? _sugerencia;
  Celebracion? _celebracion;
  Set<String> _conCapsula = const {};
  List<Logro> _logros = const [];
  List<Logro> _logrosNuevos = const [];
  final Set<String> _enviando = {};
  bool _cargado = false;

  DateTime get ahora => _relojHoy();

  /// El día del usuario (no el de UTC).
  DateTime get hoy => Fechas.soloFecha(_relojHoy());

  bool get cargado => _cargado;
  List<Habito> get habitos => _habitos;
  Sugerencia? get sugerencia => _sugerencia;

  /// Lo que se lista en "Para hoy": los programados hoy y los de "N por semana" (se cumplen cualquier día).
  List<Habito> get paraHoy => [
    for (final h in _habitos)
      if (h.hoy?.programado ?? false) h,
    for (final h in _habitos)
      if (h.frecuencia is NPorSemana) h,
  ];

  /// Lo pendiente, arriba: por prioridad y después por nombre (doc. 07).
  List<Habito> get pendientes => _ordenados(paraHoy.where((h) => !(h.hoy?.cumplido ?? false)));

  /// "Hechos hoy", al final y en el mismo orden. Desmarcar uno lo regresa a su lugar.
  List<Habito> get hechos => _ordenados(paraHoy.where((h) => h.hoy?.cumplido ?? false));

  static List<Habito> _ordenados(Iterable<Habito> lista) => lista.toList()
    ..sort((a, b) {
      final p = a.prioridad.compareTo(b.prioridad);
      if (p != 0) {
        return p;
      }
      final n = a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
      return n != 0 ? n : a.id.compareTo(b.id);
    });

  /// El hábito del widget "Próximo hito": el de la racha más larga (empates: por prioridad y nombre).
  Habito? get habitoDelHito {
    final activos = _ordenados(_habitos.where((h) => h.activo));
    if (activos.isEmpty) {
      return null;
    }
    return activos.reduce((a, b) => b.racha.actual > a.racha.actual ? b : a);
  }

  /// Meta semanal OMS; `null` si no hay hábitos aeróbicos (o falló la semana).
  ActividadSemanal? get actividadSemanal => _semana?.actividadSemanal;

  /// Índice del consejo con evidencia de hoy.
  int get consejoDelDia => ConsejosEvidencia.delDia(hoy);

  /// "Esta semana, por hábito": el % de lunes a hoy de cada hábito activo, por prioridad y nombre.
  List<({Habito habito, double cumplimiento})> get semanaPorHabito {
    final porId = {for (final p in _semana?.porHabito ?? const <ProgresoHabito>[]) p.habitoId: p.cumplimiento};
    return [
      for (final h in _ordenados(_habitos.where((h) => h.activo)))
        if (porId[h.id] case final c?) (habito: h, cumplimiento: c),
    ];
  }

  /// Días del mes actual en que el protector perdonó la falla de algún hábito (escudo en el calendario de Hoy).
  Set<int> get protegidosMes => {
    for (final d in _protegidos)
      if (d.year == hoy.year && d.month == hoy.month) d.day,
  };

  /// "Último logro" (Paso 11): la insignia obtenida más reciente; `null` si aún no hay.
  Logro? get ultimoLogro => ultimoObtenido(_logros);

  /// "Tu próxima insignia" cuando aún no hay ninguna: la que va más avanzada.
  Logro? get proximoLogro => proximoPorObtener(_logros);

  /// Los logros recién obtenidos (para avisarlos una vez); después de leerlos queda vacío.
  List<Logro> tomarLogrosNuevos() {
    final n = _logrosNuevos;
    _logrosNuevos = const [];
    return n;
  }

  /// La celebración pendiente, una sola vez: después de leerla queda en `null`.
  Celebracion? tomarCelebracion() {
    final c = _celebracion;
    _celebracion = null;
    return c;
  }

  /// "N de M": solo cuentan los programados hoy.
  int get totalHoy => _habitos.where((h) => h.hoy?.programado ?? false).length;
  int get cumplidosHoy => _habitos.where((h) => (h.hoy?.programado ?? false) && (h.hoy?.cumplido ?? false)).length;
  double get avanceHoy => totalHoy == 0 ? 0 : cumplidosHoy / totalHoy;

  bool tieneCapsula(String habitoId) => _conCapsula.contains(habitoId);
  bool enviando(String habitoId) => _enviando.contains(habitoId);

  /// Intensidad de lunes a domingo; los días que aún no llegan van en `null`.
  List<int?> get nivelesSemana {
    final lunes = Fechas.inicioSemana(hoy);
    final porDia = {for (final d in _semana?.porDia ?? const <ProgresoDia>[]) d.fecha: d};
    return [
      for (var i = 0; i < 7; i++)
        switch (lunes.add(Duration(days: i))) {
          final dia when dia.isAfter(hoy) => null,
          final dia => nivelDeCumplimiento(porDia[dia]?.cumplimiento ?? 0),
        },
    ];
  }

  /// % de cumplimiento del mes hasta hoy (de `GET /progreso?periodo=mes`); `null` si no cargó.
  double? get cumplimientoMes => _mes?.cumplimiento;

  /// Día del mes → intensidad, para el calendario ("Tu mes").
  Map<int, int> get nivelesMes => {
    for (final d in _mes?.porDia ?? const <ProgresoDia>[])
      if (d.fecha.month == hoy.month && !d.fecha.isAfter(hoy)) d.fecha.day: nivelDeCumplimiento(d.cumplimiento ?? 0),
  };

  Future<Result<void>> _cargar() async {
    final dia = hoy;
    final pedidos = <Future<Result<Object?>>>[
      _habitosRepo.listar(fecha: dia),
      _repoProgreso.obtener(Periodo.semana, fecha: dia),
      _repoProgreso.obtener(Periodo.mes, fecha: dia),
      _repoEscalera.sugerencias(),
      _repoCapsulas.listar(estado: EstadoCapsula.sellada),
    ];
    // Los logros se piden a la vez que lo demás (no retrasan la pantalla), después de los hábitos.
    final logros = _repoLogros?.listar();
    final resultados = await Future.wait(pedidos);
    switch (resultados[0]) {
      case Fallo(:final error):
        return Result.fallo(error);
      case Exito(:final valor):
        _habitos = valor! as List<Habito>;
    }
    _semana = resultados[1].valorONulo as Progreso?;
    _mes = resultados[2].valorONulo as Progreso?;
    final sugerencias = resultados[3].valorONulo as List<Sugerencia>?;
    _sugerencia = sugerencias?.where((s) => s.estado == EstadoSugerencia.pendiente).firstOrNull;
    final capsulas = resultados[4].valorONulo as List<Capsula>?;
    _conCapsula = {for (final c in capsulas ?? const <Capsula>[]) c.habitoId};
    // Logros: opcionales (si fallan, no hay tarjeta). Al volver a Hoy también se revisan los nuevos (por ejemplo, el
    // de la primera intención al crear un hábito).
    await _refrescarLogros(logros);
    // Escudos del calendario: los días protegidos de cada hábito activo en el mes. Son opcionales: si fallan, no hay.
    final primero = DateTime.utc(dia.year, dia.month);
    final protegidos = await Future.wait([
      for (final h in _habitos.where((h) => h.activo)) _habitosRepo.diasProtegidos(h.id, desde: primero, hasta: dia),
    ]);
    _protegidos = {
      for (final r in protegidos)
        for (final d in r.valorONulo ?? const <DateTime>{}) Fechas.soloFecha(d),
    };
    _cargado = true;
    notifyListeners();
    return const Result.exito(null);
  }

  /// Check-in de un toque: marca o desmarca el hábito **hoy**.
  ///
  /// La pantalla cambia al instante (racha incluida) y, si el servidor falla, vuelve a como estaba y devuelve el
  /// error para avisarlo. Reusa el `id` del check-in de hoy si ya existe: reenviarlo no duplica (idempotente).
  ///
  /// **Desmarcar** (v1.9) **borra** el check-in (`DELETE …/registros/{id}`, o `"deshacer"` en la cola sin conexión):
  /// el día vuelve a estar pendiente. Nunca se manda `cumplido: false`, que la base cuenta como "no lo hice" y gasta
  /// el protector o rompe la racha.
  Future<ErrorApp?> alternar(Habito habito) async {
    if (_enviando.contains(habito.id)) {
      return null;
    }
    final anterior = habito;
    final cumplido = !(habito.hoy?.cumplido ?? false);
    final existente = habito.hoy?.registro?.id;
    final id = existente == null || existente.isEmpty ? _generadorId.v4() : existente;
    // La racha solo cambia si hoy cuenta: un día programado de un hábito diario o por días. En "N por semana" la
    // racha es de semanas completas y la decide el servidor; un día no programado (p. ej., domingo en un L–V) no suma.
    // Antes se sumaba 1 siempre y, al responder el servidor, regresaba a 0 (pregunta de Jael, 29-nov).
    final cuentaHoy = (habito.hoy?.programado ?? false) && habito.frecuencia is! NPorSemana;
    final estimada = cuentaHoy ? max(0, habito.racha.actual + (cumplido ? 1 : -1)) : habito.racha.actual;
    _reemplazar(
      habito.copyWith(
        racha: Racha(
          actual: estimada,
          maxima: max(habito.racha.maxima, estimada),
          ultimaFecha: habito.racha.ultimaFecha,
        ),
        hoy: HoyHabito(
          fecha: hoy,
          programado: habito.hoy?.programado ?? false,
          registro: cumplido ? RegistroDeHoy(id: id, cumplido: true, valor: habito.meta) : null,
        ),
      ),
    );
    _enviando.add(habito.id);
    notifyListeners();

    final resultado = cumplido
        ? await _repoRegistros.registrar(
            NuevoRegistro(
              id: id,
              habitoId: habito.id,
              fecha: hoy,
              cumplido: true,
              valor: habito.meta,
              origen: OrigenRegistro.rapido,
            ),
          )
        : await _repoRegistros.deshacer(NuevoRegistro.deshacer(id: id, habitoId: habito.id, fecha: hoy));
    _enviando.remove(habito.id);
    switch (resultado) {
      case Exito(:final valor):
        final actual = _habitos.firstWhere((h) => h.id == habito.id);
        if (cumplido) {
          final hito = Hitos.cruzado(anterior.racha.actual, valor.rachaActual);
          if (hito != null) {
            _celebracion = (habito: habito.nombre, hito: hito);
          }
        }
        _reemplazar(
          actual.copyWith(
            racha: Racha(
              actual: valor.rachaActual,
              maxima: max(actual.racha.maxima, valor.rachaActual),
              ultimaFecha: cumplido ? hoy : actual.racha.ultimaFecha,
            ),
          ),
        );
        notifyListeners();
        await _refrescarProgreso();
        await _refrescarLogros();
        return null;
      case Fallo(:final error):
        _reemplazar(anterior);
        notifyListeners();
        return error;
    }
  }

  Future<Result<RespuestaSugerencia>> _responder(bool aceptar) async {
    final s = _sugerencia;
    if (s == null) {
      return const Result.fallo(ErrorApp(TipoError.noEncontrado));
    }
    final r = await _repoEscalera.responder(s.id, aceptar: aceptar);
    if (r is Exito || r.errorONulo?.tipo == TipoError.sugerenciaResuelta) {
      // Resuelta (o ya lo estaba): se quita y se recarga para ver la nueva meta y nivel.
      _sugerencia = null;
      notifyListeners();
      await _cargar();
    }
    return r;
  }

  /// La semana y el mes cambian con cada check-in; se recargan sin bloquear la pantalla.
  Future<void> _refrescarProgreso() async {
    final dia = hoy;
    final semana = await _repoProgreso.obtener(Periodo.semana, fecha: dia);
    final mes = await _repoProgreso.obtener(Periodo.mes, fecha: dia);
    _semana = semana.valorONulo ?? _semana;
    _mes = mes.valorONulo ?? _mes;
    notifyListeners();
  }

  /// Lee los logros (los otorga la base) y anota los nuevos para avisarlos.
  Future<void> _refrescarLogros([Future<Result<List<Logro>>>? pedido]) async {
    final futuro = pedido ?? _repoLogros?.listar();
    if (futuro == null) {
      return;
    }
    final lista = (await futuro).valorONulo;
    if (lista == null) {
      return;
    }
    _logros = lista;
    final nuevos = await _novedades?.revisar(lista) ?? const <Logro>[];
    if (nuevos.isNotEmpty) {
      _logrosNuevos = [..._logrosNuevos, ...nuevos];
    }
    notifyListeners();
  }

  void _reemplazar(Habito nuevo) {
    _habitos = [for (final h in _habitos) h.id == nuevo.id ? nuevo : h];
  }

  @override
  void dispose() {
    cargar.dispose();
    responder.dispose();
    super.dispose();
  }
}
