import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/utils/fechas.dart';

void main() {
  test('nombres de los meses en español', () {
    expect(Fechas.nombreMes(1), 'Enero');
    expect(Fechas.nombreMes(10), 'Octubre');
    expect(Fechas.nombreMes(12), 'Diciembre');
    expect(() => Fechas.nombreMes(0), throwsRangeError);
    expect(() => Fechas.nombreMes(13), throwsRangeError);
  });

  test('la semana empieza en lunes (L M M J V S D)', () {
    expect(Fechas.inicialesSemana, ['L', 'M', 'M', 'J', 'V', 'S', 'D']);
    expect(Fechas.diasSemana.first, 'lunes');
    expect(Fechas.diasSemana.last, 'domingo');
  });

  test('días de cada mes, con bisiestos', () {
    expect(Fechas.diasDelMes(2026, 10), 31);
    expect(Fechas.diasDelMes(2026, 11), 30);
    expect(Fechas.diasDelMes(2026, 2), 28);
    expect(Fechas.diasDelMes(2028, 2), 29);
    expect(Fechas.diasDelMes(2100, 2), 28);
    expect(Fechas.diasDelMes(2026, 12), 31);
  });

  test('desfase de la cuadrícula: octubre de 2026 empieza en jueves, como en el bosquejo', () {
    expect(Fechas.desfaseLunes(2026, 10), 3);
    expect(Fechas.desfaseLunes(2026, 6), 0); // 1 de junio de 2026 es lunes
    expect(Fechas.desfaseLunes(2026, 11), 6); // 1 de noviembre de 2026 es domingo
  });

  test('día y mes', () {
    expect(Fechas.diaYMes(8, 11), '8 de noviembre');
  });

  test('lunes de una semana ISO (la inversa de semanaIso), con los cambios de año', () {
    expect(Fechas.lunesDeSemanaIso('2026-W47'), DateTime.utc(2026, 11, 16));
    expect(Fechas.lunesDeSemanaIso('2026-W01'), DateTime.utc(2025, 12, 29));
    expect(Fechas.lunesDeSemanaIso('2026-W53'), DateTime.utc(2026, 12, 28));
    expect(Fechas.lunesDeSemanaIso('2027-W53'), isNull, reason: '2027 tiene 52 semanas');
    expect(Fechas.lunesDeSemanaIso('2026-W00'), isNull);
    expect(Fechas.lunesDeSemanaIso('2026-47'), isNull);
    for (var d = DateTime.utc(2025, 12, 1); d.isBefore(DateTime.utc(2027, 2, 1)); d = d.add(const Duration(days: 1))) {
      expect(Fechas.lunesDeSemanaIso(Fechas.semanaIso(d)), Fechas.inicioSemana(d), reason: '$d');
    }
  });
}
