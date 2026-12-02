import 'package:flutter/foundation.dart';

import '../../../data/repositories/cuenta/cuenta_repository.dart';
import '../../../data/repositories/laboratorio/laboratorio_repository.dart';
import '../../../data/repositories/senales/senales_repository.dart';
import '../../../data/services/api/errores_api.dart';
import '../../../domain/models/laboratorio.dart';
import '../../../domain/models/usuario.dart';
import '../../../utils/avisos_seguros.dart';
import '../../../utils/command.dart';
import '../../../utils/fechas.dart';
import '../../../utils/reloj.dart';
import '../../../utils/result.dart';
import '../../../utils/validadores.dart';

/// `/laboratorio` (Paso 13, bosquejo 07): la señal del día (ánimo y energía 1–5), la tendencia de los últimos 30
/// días y las perspectivas de la semana (contrato §6.8).
///
/// - **Consentimiento:** la señal es opcional. Si la cuenta no lo dio (o la API responde 403
///   `consentimiento-requerido`), [pideConsentimiento] se enciende y la pantalla abre el diálogo.
/// - **Perspectivas:** por semana ISO, de la última completa hacia atrás ([semanasAtras] como mucho). Con la analítica
///   caída (503) se muestra la copia guardada ([desdeCopia]); sin copia, el error.
class LaboratorioViewModel extends ChangeNotifier with AvisosSeguros {
  LaboratorioViewModel({
    required SenalesRepository senales,
    required LaboratorioRepository laboratorio,
    required CuentaRepository cuenta,
    Reloj reloj = relojDelSistema,
  }) : _repoSenales = senales,
       _repoLab = laboratorio,
       _repoCuenta = cuenta,
       _relojLab = reloj {
    cargar = Command0<void>(_cargar);
    guardarSenal = Command0<Senal>(_guardarSenal);
    activarSenales = Command0<ResultadoConsentimiento>(_activarSenales);
  }

  final SenalesRepository _repoSenales;
  final LaboratorioRepository _repoLab;
  final CuentaRepository _repoCuenta;
  final Reloj _relojLab;

  /// Días de la gráfica de ánimo y energía.
  static const int diasTendencia = 30;

  /// Cuántas semanas atrás se pueden revisar (≈ 3 meses).
  static const int semanasAtras = 12;

  late final Command0<void> cargar;
  late final Command0<Senal> guardarSenal;
  late final Command0<ResultadoConsentimiento> activarSenales;

  DateTime get hoy => Fechas.soloFecha(_relojLab());

  // ───────────────────────── Señal del día ─────────────────────────

  bool? _consiente;
  List<Senal> _recientes = const [];
  int? _animo;
  int? _energia;
  bool _pideConsentimiento = false;
  bool _cargado = false;

  /// Ya hay datos que mostrar (de la copia o del servidor): recargar ya no oculta la tarjeta de la señal.
  bool get cargado => _cargado;

  /// `null` si no se supo (sin conexión): se deja intentar y, si hace falta, la API responde 403.
  bool? get consiente => _consiente;

  /// Las señales de los últimos [diasTendencia] días, de la más vieja a la más nueva.
  List<Senal> get recientes => _recientes;

  Senal? get senalDeHoy => _recientes.where((s) => s.fecha == hoy).firstOrNull;

  int? get animo => _animo;
  int? get energia => _energia;

  /// Hay algo que guardar: los dos valores elegidos y distintos de la señal de hoy.
  bool get puedeGuardar {
    final a = _animo;
    final e = _energia;
    final h = senalDeHoy;
    return a != null && e != null && (h == null || h.animo != a || h.energia != e) && _consiente != false;
  }

  /// `true` si la señal de hoy ya está guardada tal como se ve.
  bool get guardadaHoy {
    final h = senalDeHoy;
    return h != null && h.animo == _animo && h.energia == _energia;
  }

  /// La pantalla debe abrir el diálogo de consentimiento (una vez; luego llama a [consentimientoAtendido]).
  bool get pideConsentimiento => _pideConsentimiento;

  void elegirAnimo(int valor) => _elegir(() => _animo = valor, valor);

  void elegirEnergia(int valor) => _elegir(() => _energia = valor, valor);

  void _elegir(void Function() asignar, int valor) {
    if (Validadores.animoEnergia(valor) != null) {
      return;
    }
    asignar();
    // Sin consentimiento la pantalla no muestra los botones; si llegara a pasar, se pide antes de guardar.
    _pideConsentimiento = _consiente == false;
    notifyListeners();
  }

  void consentimientoAtendido() {
    _pideConsentimiento = false;
    notifyListeners();
  }

  double? _promedio(int Function(Senal s) valor) =>
      _recientes.isEmpty ? null : _recientes.map(valor).reduce((a, b) => a + b) / _recientes.length;

  double? get promedioAnimo => _promedio((s) => s.animo);
  double? get promedioEnergia => _promedio((s) => s.energia);

  // ───────────────────────── Perspectivas ─────────────────────────

  late String _semana = ultimaCompleta;
  Perspectivas? _perspectivas;
  bool _desdeCopia = false;
  bool _cargandoPerspectivas = false;
  ErrorApp? _errorPerspectivas;

  /// La última semana completa (la que da la API por omisión).
  String get ultimaCompleta => Fechas.semanaIso(hoy.subtract(const Duration(days: 7)));

  String get semana => _semana;
  Perspectivas? get perspectivas => _perspectivas;

  /// `true` si [perspectivas] es la copia guardada porque la analítica no respondió (503).
  bool get desdeCopia => _desdeCopia;
  bool get cargandoPerspectivas => _cargandoPerspectivas;

  /// Error de las perspectivas cuando no hay nada que mostrar (la señal sigue funcionando).
  ErrorApp? get errorPerspectivas => _errorPerspectivas;

  /// Lunes y domingo de la semana que se ve.
  ({DateTime desde, DateTime hasta}) get rangoSemana {
    final lunes = Fechas.lunesDeSemanaIso(_semana)!;
    return (desde: lunes, hasta: lunes.add(const Duration(days: 6)));
  }

  String get _masVieja => Fechas.semanaIso(hoy.subtract(const Duration(days: 7 * semanasAtras)));

  bool get puedeIrAtras => _semana.compareTo(_masVieja) > 0;
  bool get puedeIrAdelante => _semana.compareTo(ultimaCompleta) < 0;

  Future<void> semanaAnterior() => _moverSemana(-7);
  Future<void> semanaSiguiente() => _moverSemana(7);

  Future<void> _moverSemana(int dias) async {
    if (dias < 0 ? !puedeIrAtras : !puedeIrAdelante) {
      return;
    }
    await _cargarPerspectivas(Fechas.semanaIso(rangoSemana.desde.add(Duration(days: dias))));
  }

  /// Vuelve a pedir la semana que se ve (botón Reintentar de las perspectivas).
  Future<void> reintentarPerspectivas() => _cargarPerspectivas(_semana);

  Future<void> _cargarPerspectivas(String semana) async {
    _semana = semana;
    _cargandoPerspectivas = true;
    _errorPerspectivas = null;
    notifyListeners();
    final r = await _repoLab.perspectivas(semana: semana);
    if (_semana != semana) {
      return; // Ya se pidió otra semana.
    }
    switch (r) {
      case Exito(:final valor):
        _perspectivas = valor;
        _desdeCopia = false;
      case Fallo(:final error) when error.tipo == TipoError.analiticaNoDisponible:
        // "Laboratorio muestra lo último guardado" (contrato §3): la de esa semana o, en la última, la más reciente.
        final copia =
            await _repoLab.guardadas(semana: semana) ?? (semana == ultimaCompleta ? await _repoLab.guardadas() : null);
        _perspectivas = copia;
        _desdeCopia = copia != null;
        _errorPerspectivas = copia == null ? error : null;
        if (copia != null) {
          _semana = copia.semana;
        }
      case Fallo(:final error):
        _perspectivas = null;
        _desdeCopia = false;
        _errorPerspectivas = error;
    }
    _cargandoPerspectivas = false;
    notifyListeners();
  }

  // ───────────────────────── Comandos ─────────────────────────

  Future<Result<void>> _cargar() async {
    final desde = hoy.subtract(const Duration(days: diasTendencia - 1));
    final resultados = await Future.wait<Object?>([
      _repoCuenta.obtener(),
      _repoSenales.listar(desde: desde, hasta: hoy),
      _cargarPerspectivas(_semana),
    ]);
    final cuenta = resultados[0]! as Result<Cuenta>;
    final senales = resultados[1]! as Result<List<Senal>>;
    if (cuenta case Exito(:final valor)) {
      _consiente = valor.consentimientoSenales;
    }
    switch (senales) {
      case Exito(:final valor):
        _recientes = valor;
        final h = senalDeHoy;
        _animo = h?.animo ?? _animo;
        _energia = h?.energia ?? _energia;
      case Fallo(:final error):
        // Sin consentimiento no hay señales que leer: no es un error de la pantalla.
        if (_consiente != false && error.tipo != TipoError.consentimientoRequerido) {
          notifyListeners();
          return Result.fallo(error);
        }
        _recientes = const [];
    }
    _cargado = true;
    notifyListeners();
    return const Result.exito(null);
  }

  Future<Result<Senal>> _guardarSenal() async {
    final a = _animo;
    final e = _energia;
    if (a == null || e == null) {
      return const Result.fallo(ErrorApp(TipoError.validacion));
    }
    if (_consiente == false) {
      _pideConsentimiento = true;
      notifyListeners();
      return const Result.fallo(ErrorApp(TipoError.consentimientoRequerido));
    }
    final r = await _repoSenales.guardar(Senal(fecha: hoy, animo: a, energia: e));
    switch (r) {
      case Exito(:final valor):
        _consiente = true;
        _recientes = [..._recientes.where((s) => s.fecha != valor.fecha), valor]
          ..sort((x, y) => x.fecha.compareTo(y.fecha));
      case Fallo(:final error) when error.tipo == TipoError.consentimientoRequerido:
        _consiente = false;
        _pideConsentimiento = true;
      case Fallo():
        break;
    }
    notifyListeners();
    return r;
  }

  /// `PUT /cuenta/consentimientos {"senales": true}`; si ya había ánimo y energía elegidos, guarda la señal.
  Future<Result<ResultadoConsentimiento>> _activarSenales() async {
    final r = await _repoCuenta.cambiarConsentimiento(senales: true);
    if (r case Exito(:final valor)) {
      _consiente = valor.senales;
      notifyListeners();
      if (_animo != null && _energia != null) {
        await guardarSenal.ejecutar();
      }
    }
    return r;
  }

  @override
  void dispose() {
    cargar.dispose();
    guardarSenal.dispose();
    activarSenales.dispose();
    super.dispose();
  }
}
