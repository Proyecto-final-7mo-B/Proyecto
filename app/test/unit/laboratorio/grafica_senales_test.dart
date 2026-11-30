import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/domain/models/laboratorio.dart';
import 'package:kaizen/ui/laboratorio/widgets/grafica_senales.dart';

/// Ánimo y energía en barras por semana (revisión de Jael, 29-nov).
void main() {
  test('una barra por semana (lunes) que toca los 30 días, con el promedio de sus señales; sin señal, null', () {
    final hasta = DateTime.utc(2026, 11, 25); // miércoles
    final desde = hasta.subtract(const Duration(days: 29)); // lunes 27-oct
    final senales = [
      Senal(fecha: DateTime.utc(2026, 10, 26), animo: 1, energia: 1), // fuera del rango: no cuenta
      Senal(fecha: DateTime.utc(2026, 10, 27), animo: 4, energia: 2),
      Senal(fecha: DateTime.utc(2026, 10, 28), animo: 2, energia: 4),
      Senal(fecha: DateTime.utc(2026, 11, 24), animo: 5, energia: 3),
    ];
    final semanas = GraficaSenales.porSemana(senales, desde, hasta);
    expect(semanas.map((s) => s.lunes), [
      DateTime.utc(2026, 10, 26),
      DateTime.utc(2026, 11, 2),
      DateTime.utc(2026, 11, 9),
      DateTime.utc(2026, 11, 16),
      DateTime.utc(2026, 11, 23),
    ]);
    expect((semanas.first.animo, semanas.first.energia, semanas.first.dias), (3.0, 3.0, 2));
    expect(semanas[1].animo, isNull);
    expect((semanas.last.animo, semanas.last.energia), (5.0, 3.0));
  });
}
