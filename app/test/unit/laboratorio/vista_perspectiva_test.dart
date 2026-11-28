import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/domain/models/evidencia.dart';
import 'package:kaizen/domain/models/laboratorio.dart';
import 'package:kaizen/l10n/gen/app_localizations.dart';
import 'package:kaizen/ui/core/tema/colores.dart';
import 'package:kaizen/ui/laboratorio/widgets/tarjeta_perspectiva.dart';

/// Cómo se ve cada tipo de perspectiva del contrato (§6.8), incluidos los casos que la demo no trae.
void main() {
  final t = lookupAppLocalizations(const Locale('es'));
  VistaPerspectiva vista(Perspectiva p) => TarjetaPerspectiva.vista(p, t);

  test('asociación: el signo del delta y la variable', () {
    final baja = vista(
      const Perspectiva(
        tipo: TipoPerspectiva.asociacion,
        categoria: 'Finanzas',
        variable: 'animo',
        delta: -0.36,
        diasCon: 7,
        diasSin: 9,
        texto: '…',
      ),
    );
    expect((baja.titulo, baja.valor, baja.pie), ('Finanzas y ánimo', '−0.4', '16 días de datos'));
    final sinDatos = vista(const Perspectiva(tipo: TipoPerspectiva.asociacion, texto: '…'));
    expect((sinDatos.valor, sinDatos.pie), (null, null));
  });

  test('franja horaria: mañana, tarde, noche y una que no se conoce', () {
    String? franja(String? f) => vista(Perspectiva(tipo: TipoPerspectiva.franjaHoraria, franja: f, texto: '…')).valor;
    expect(
      [franja('manana'), franja('tarde'), franja('noche'), franja('madrugada')],
      ['Mañana', 'Tarde', 'Noche', 'madrugada'],
    );
    expect(vista(const Perspectiva(tipo: TipoPerspectiva.franjaHoraria, texto: '…')).pie, isNull);
  });

  test('rango de la evidencia: color e ícono según la zona; sin óptimo solo dice la zona', () {
    Perspectiva rango(ZonaEvidencia z, {bool conOptimo = true}) => Perspectiva(
      tipo: TipoPerspectiva.rangoEvidencia,
      subcategoria: 'Sueño',
      zona: z,
      volumen: 6.5,
      optimoDesde: conOptimo ? 7 : null,
      optimoHasta: conOptimo ? 9 : null,
      texto: '…',
    );
    expect(vista(rango(ZonaEvidencia.bajo)).pie, 'Recomendado: 7–9 · Por debajo de lo recomendado');
    expect(vista(rango(ZonaEvidencia.bajo)).color, KaizenColores.azul600);
    expect(vista(rango(ZonaEvidencia.optimo)).color, KaizenColores.verdeProgreso);
    expect(vista(rango(ZonaEvidencia.alto)).pie, endsWith('Más de lo necesario'));
    expect(vista(rango(ZonaEvidencia.excesivo)).color, KaizenColores.avisoTexto);
    expect(vista(rango(ZonaEvidencia.excesivo, conOptimo: false)).pie, 'Más de lo recomendado');
    expect(vista(rango(ZonaEvidencia.sinReferencia, conOptimo: false)).pie, '');
    expect(vista(rango(ZonaEvidencia.bajo)).titulo, 'Sueño según la evidencia');
    expect(vista(rango(ZonaEvidencia.bajo)).valor, '6.5');
  });

  test('un tipo nuevo se ve con su texto, sin número', () {
    final otra = vista(const Perspectiva(tipo: TipoPerspectiva.desconocido, texto: 'Algo nuevo'));
    expect((otra.titulo, otra.valor, otra.pie), ('Perspectiva', null, null));
    expect(vista(const Perspectiva(tipo: TipoPerspectiva.desconocido, categoria: 'Salud', texto: '…')).titulo, 'Salud');
    final capsula = vista(const Perspectiva(tipo: TipoPerspectiva.capsulaCercana, texto: '…'));
    expect((capsula.valor, capsula.pie), (null, null));
    final riesgo = vista(const Perspectiva(tipo: TipoPerspectiva.riesgoAbandono, texto: '…'));
    expect(riesgo.valor, isNull);
    final formado = vista(const Perspectiva(tipo: TipoPerspectiva.habitoFormado, texto: '…'));
    expect(formado.valor, isNull);
  });
}
