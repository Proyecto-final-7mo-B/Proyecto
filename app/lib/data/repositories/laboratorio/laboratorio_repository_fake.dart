import '../../../domain/models/evidencia.dart';
import '../../../domain/models/laboratorio.dart';
import '../../../utils/fechas.dart';
import '../../../utils/result.dart';
import '../../fake/datos_demo.dart';
import '../../services/api/errores_api.dart';
import 'laboratorio_repository.dart';

/// Perspectivas como las arma el ETL del HomeLab (contrato §6.8), atadas a los hábitos de la demo: una perspectiva
/// solo aparece si el usuario tiene el hábito del que habla (Daniela las ve todas; Lucía, las de Leer y Tomar agua).
///
/// "Datos suficientes" se decide con las señales guardadas hasta el domingo de la semana pedida (14 o más).
class LaboratorioRepositoryFake implements LaboratorioRepository {
  LaboratorioRepositoryFake(this._datos);

  final DatosDemo _datos;

  /// Mínimo de días con datos para calcular perspectivas (contrato §6.8).
  static const int diasMinimos = 14;

  @override
  Future<Result<Perspectivas>> perspectivas({String? semana}) => _datos.ejecutar(() {
    final u = _datos.usuarioDeSesion();
    if (!_datos.analiticaDisponible) {
      throw DatosDemo.error(TipoError.analiticaNoDisponible, 503, 'La analítica no está disponible');
    }
    final laSemana = semana ?? Fechas.semanaIso(_datos.hoy.subtract(const Duration(days: 7)));
    final lunes = Fechas.lunesDeSemanaIso(laSemana);
    if (lunes == null) {
      throw DatosDemo.validacion({'semana': 'Semana ISO (2026-W47)'});
    }
    final domingo = lunes.add(const Duration(days: 6));
    final senales = (_datos.senales[u.id]?.keys ?? const <DateTime>[]).where((f) => !f.isAfter(domingo)).length;
    if (senales < diasMinimos) {
      return Perspectivas(semana: laSemana, datosSuficientes: false, perspectivas: const []);
    }
    HabitoReferido? habito(String nombre) {
      final h = _datos.habitosDe(u.id).where((h) => h.nombre == nombre && h.activo).firstOrNull;
      return h == null ? null : HabitoReferido(id: h.id, nombre: h.nombre);
    }

    final ejercicio = habito('Ejercicio');
    final leer = habito('Leer');
    final ingles = habito('Estudiar inglés');
    final agua = habito('Tomar agua');
    final dormir = habito('Dormir 7 h');
    return Perspectivas(
      semana: laSemana,
      datosSuficientes: true,
      // El ETL corre el lunes a las 9:03 (hora del servidor) después de cerrar la semana.
      generadoEn: domingo.add(const Duration(days: 1, hours: 15, minutes: 3)),
      perspectivas: [
        if (ejercicio != null)
          Perspectiva(
            tipo: TipoPerspectiva.asociacion,
            categoria: 'Ejercicio',
            variable: 'energia',
            delta: 0.8,
            diasCon: 9,
            diasSin: 8,
            habitos: [ejercicio],
            texto: 'Los días que cumples tus hábitos de Ejercicio, tu energía promedio es 0.8 puntos mayor',
          ),
        if (dormir != null)
          Perspectiva(
            tipo: TipoPerspectiva.asociacion,
            categoria: 'Salud',
            variable: 'animo',
            delta: 0.5,
            diasCon: 10,
            diasSin: 8,
            habitos: [dormir],
            texto: 'Los días que cumples Dormir 7 h, tu ánimo promedio es 0.5 puntos mayor',
          ),
        if (leer != null)
          Perspectiva(
            tipo: TipoPerspectiva.franjaHoraria,
            categoria: 'Educación',
            franja: 'noche',
            habitos: [leer],
            texto: 'Cumples más tus hábitos de Educación cuando los registras en la noche',
          ),
        if (ingles != null)
          Perspectiva(
            tipo: TipoPerspectiva.riesgoAbandono,
            categoria: 'Educación',
            cumplimiento7d: 40,
            pendiente14d: -2.5,
            habitos: [ingles],
            texto: 'Tu constancia en Estudiar inglés bajó esta semana: un paso más pequeño puede ayudar',
          ),
        if (ejercicio != null)
          Perspectiva(
            tipo: TipoPerspectiva.rangoEvidencia,
            categoria: 'Ejercicio',
            subcategoria: 'Aeróbico moderado',
            zona: ZonaEvidencia.optimo,
            volumen: 210,
            optimoDesde: 150,
            optimoHasta: 300,
            habitos: [ejercicio],
            cita: 'Llevas 210 min de actividad esta semana; la OMS recomienda 150–300',
            texto: 'Tu actividad de la semana está dentro de lo que recomienda la evidencia',
          ),
        if (agua != null)
          Perspectiva(
            tipo: TipoPerspectiva.habitoFormado,
            categoria: 'Salud',
            dias: 66,
            habitos: [agua],
            texto: 'Tomar agua llegó a 66 días de práctica',
          ),
        if (dormir != null)
          Perspectiva(
            tipo: TipoPerspectiva.capsulaCercana,
            categoria: 'Salud',
            rachaObjetivo: 7,
            diasRestantes: 5,
            habitos: [dormir],
            texto: 'A tu cápsula de Dormir 7 h le faltan 5 días de racha',
          ),
      ],
    );
  });

  @override
  Future<Perspectivas?> guardadas({String? semana}) async => null;
}
