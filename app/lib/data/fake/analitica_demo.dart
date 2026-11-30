import 'dart:math';

import '../../utils/fechas.dart';

/// `GET /admin/analitica` del modo *fake* (Paso 17): la misma forma que deja el ETL en `panel_admin` (contrato §6.10),
/// con los títulos, preguntas y ejes del ETL (`backend/src/kaizen/etl/indicadores.py`). Las cifras del resumen y
/// varias de las series son las del ejemplo del contrato (la corrida del 28-nov sobre los datos sintéticos); las demás
/// son de ejemplo y estables (sin azar), para que las pruebas y las capturas no cambien.
Map<String, dynamic> analiticaDemo(DateTime ahora) {
  final hoy = Fechas.soloFecha(ahora);
  final ayer = hoy.subtract(const Duration(days: 1));
  String dia(DateTime d) => Fechas.iso(d);
  final generado = ahora.toUtc().subtract(const Duration(minutes: 42));
  final periodo = {'desde': dia(hoy.subtract(const Duration(days: 90))), 'hasta': dia(ayer)};

  Map<String, dynamic> ind(
    String codigo,
    String titulo,
    String pregunta,
    String grafica,
    String origen,
    Map<String, String> ejes,
    List<Map<String, dynamic>> series, {
    String? nota,
    Map<String, String>? periodoPropio,
  }) => {
    'codigo': codigo,
    'titulo': titulo,
    'pregunta': pregunta,
    'grafica': grafica,
    'origen': origen,
    'datos_sinteticos': true,
    'periodo': periodoPropio ?? periodo,
    'ejes': ejes,
    'series': series,
    'nota': nota,
    'generado_en': generado.toIso8601String(),
  };

  // I1: 90 días; sube despacio con un ciclo semanal (los fines de semana se cumple menos).
  final i1 = <Map<String, dynamic>>[];
  final valores = <double>[];
  for (var i = 89; i >= 0; i--) {
    final d = ayer.subtract(Duration(days: i));
    final finDeSemana = d.weekday >= 6 ? -6.0 : 0.0;
    final v = (46 + (89 - i) * 0.12 + 3 * sin(i / 5) + finDeSemana).clamp(0, 100).toDouble();
    valores.add(v);
    final ultimos = valores.length < 7 ? valores : valores.sublist(valores.length - 7);
    i1.add({
      'etiqueta': dia(d),
      'valor': (v * 10).round() / 10,
      'semanal': (ultimos.reduce((a, b) => a + b) / ultimos.length * 10).round() / 10,
      'n': 480 + (89 - i) % 40,
    });
  }

  return {
    'generado_en': generado.toIso8601String(),
    'proxima_corrida': generado.add(const Duration(hours: 3)).toIso8601String(),
    'datos_sinteticos': true,
    'resumen': {
      'dia': dia(ayer),
      'usuarios_registrados': 965,
      'usuarios_activos': 542,
      'variacion': -3.5,
      'cumplimiento_global': 47.0,
      'habitos_activos': 2576,
      'checkins_7d': 10217,
      'senales_7d': 2838,
      'capsulas_selladas': 229,
      'logros_otorgados': 2585,
      'por_region': [
        {'region': 'MX-CENTRO-SUR', 'registrados': 431, 'usuarios_activos': 247, 'cumplimiento': 46.1},
        {'region': 'MX-NORTE', 'registrados': 322, 'usuarios_activos': 178, 'cumplimiento': 49.4},
        {'region': 'LATAM', 'registrados': 212, 'usuarios_activos': 117, 'cumplimiento': 45.2},
      ],
    },
    'indicadores': [
      ind(
        'I1',
        'Cumplimiento diario',
        '¿Cuánto cumplen los usuarios sus hábitos, día a día?',
        'lineas',
        'resumen_diario (MongoDB)',
        {'x': 'Día', 'y': '% de hábitos cumplidos'},
        i1,
      ),
      ind(
        'I2',
        'Rachas por categoría',
        '¿Qué tan largas son las rachas actuales en cada categoría?',
        'boxplot',
        'racha (PostgreSQL, vía ETL)',
        {'x': 'Categoría', 'y': 'Racha actual (días)'},
        [
          {'etiqueta': 'Ejercicio', 'min': 0, 'q1': 2, 'mediana': 6, 'q3': 13, 'max': 58, 'promedio': 8.9, 'n': 742},
          {'etiqueta': 'Salud', 'min': 0, 'q1': 3, 'mediana': 8, 'q3': 17, 'max': 71, 'promedio': 11.4, 'n': 688},
          {'etiqueta': 'Bienestar', 'min': 0, 'q1': 2, 'mediana': 5, 'q3': 11, 'max': 49, 'promedio': 7.6, 'n': 521},
          {'etiqueta': 'Educación', 'min': 0, 'q1': 1, 'mediana': 4, 'q3': 9, 'max': 44, 'promedio': 6.2, 'n': 403},
          {'etiqueta': 'Finanzas', 'min': 0, 'q1': 1, 'mediana': 3, 'q3': 7, 'max': 33, 'promedio': 4.8, 'n': 222},
        ],
        periodoPropio: {'desde': dia(ayer), 'hasta': dia(ayer)},
      ),
      ind(
        'I3',
        'Usuarios activos por región',
        '¿Cuántos usuarios activos tiene cada región (fragmento de la base)?',
        'barras',
        'resumen_diario (MongoDB)',
        {'x': 'Región', 'y': 'Usuarios activos (promedio diario, 7 días)'},
        [
          {'etiqueta': 'MX-CENTRO-SUR', 'valor': 351.4, 'registrados': 431},
          {'etiqueta': 'MX-NORTE', 'valor': 265.6, 'registrados': 322},
          {'etiqueta': 'LATAM', 'valor': 168.3, 'registrados': 212},
        ],
        periodoPropio: {'desde': dia(hoy.subtract(const Duration(days: 7))), 'hasta': dia(ayer)},
      ),
      ind(
        'I4',
        'Efecto de la Escalera',
        '¿Cambia el cumplimiento después de aceptar un micro-paso?',
        'barras_agrupadas',
        'sugerencia_ajuste y registro (PostgreSQL, vía ETL)',
        {'x': 'Ajuste aceptado', 'y': '% de cumplimiento (14 días)'},
        [
          {
            'etiqueta': 'Subir · constancia alta',
            'tipo': 'subir',
            'motivo': 'cumplimiento_alto',
            'antes': 61.2,
            'despues': 70.4,
            'n': 214,
          },
          {
            'etiqueta': 'Bajar · constancia baja',
            'tipo': 'bajar',
            'motivo': 'cumplimiento_bajo',
            'antes': 38.5,
            'despues': 52.7,
            'n': 96,
          },
          {
            'etiqueta': 'Bajar · meta excesiva',
            'tipo': 'bajar',
            'motivo': 'excede_maximo',
            'antes': 55.0,
            'despues': 63.1,
            'n': 41,
          },
        ],
      ),
      ind(
        'I5',
        'Hábitos, ánimo y energía',
        '¿Qué categorías acompañan días con más ánimo o energía? (asociación, no causa)',
        'mapa_calor',
        'resumen_diario y senal_diaria (MongoDB)',
        {'x': 'Variable', 'y': 'Categoría', 'valor': 'Diferencia promedio (puntos de 1 a 5)'},
        [
          {'etiqueta': 'Ejercicio', 'variable': 'animo', 'valor': 0.31, 'n': 412},
          {'etiqueta': 'Ejercicio', 'variable': 'energia', 'valor': 0.48, 'n': 412},
          {'etiqueta': 'Salud', 'variable': 'animo', 'valor': 0.22, 'n': 388},
          {'etiqueta': 'Salud', 'variable': 'energia', 'valor': 0.35, 'n': 388},
          {'etiqueta': 'Bienestar', 'variable': 'animo', 'valor': 0.27, 'n': 297},
          {'etiqueta': 'Bienestar', 'variable': 'energia', 'valor': 0.12, 'n': 297},
          {'etiqueta': 'Educación', 'variable': 'animo', 'valor': 0.08, 'n': 205},
          {'etiqueta': 'Educación', 'variable': 'energia', 'valor': -0.04, 'n': 205},
        ],
        nota: 'Finanzas no aparece: menos de 5 usuarios con señales y ese hábito en la ventana.',
      ),
      ind(
        'I6',
        'Retención con cápsula',
        '¿Siguen activos los hábitos con cápsula más que los que no la tienen?',
        'barras_agrupadas',
        'resumen_diario (MongoDB)',
        {'x': 'Días desde que se creó el hábito', 'y': '% de hábitos que siguen activos'},
        [
          {
            'etiqueta': '30 días',
            'con_capsula': 86.5,
            'sin_capsula': 87.9,
            'n_con_capsula': 203,
            'n_sin_capsula': 1544,
          },
          {
            'etiqueta': '60 días',
            'con_capsula': 81.0,
            'sin_capsula': 76.4,
            'n_con_capsula': 171,
            'n_sin_capsula': 1210,
          },
          {'etiqueta': '90 días', 'con_capsula': 74.8, 'sin_capsula': 66.2, 'n_con_capsula': 122, 'n_sin_capsula': 860},
        ],
        periodoPropio: {'desde': dia(hoy.subtract(const Duration(days: 120))), 'hasta': dia(ayer)},
      ),
      ind(
        'I7',
        'Metas y evidencia',
        '¿Qué tan cerca de lo recomendado por la evidencia están las metas?',
        'barras_apiladas',
        'v_habito_evidencia (PostgreSQL, vía ETL)',
        {'x': 'Hábitos activos', 'y': 'Subcategoría'},
        [
          for (final (sub, cat, bajo, optimo, alto, excesivo) in const [
            ('Aeróbico moderado', 'Ejercicio', 48, 121, 22, 6),
            ('Pasos', 'Ejercicio', 37, 98, 15, 2),
            ('Fuerza', 'Ejercicio', 12, 61, 9, 1),
            ('Sueño', 'Salud', 31, 140, 18, 0),
            ('Hidratación', 'Salud', 44, 96, 21, 3),
            ('Meditación', 'Bienestar', 25, 77, 11, 0),
            ('Lectura', 'Educación', 19, 82, 14, 0),
            ('Ahorro', 'Finanzas', 0, 0, 0, 0),
          ])
            {
              'etiqueta': sub,
              'categoria': cat,
              'n': bajo + optimo + alto + excesivo + (sub == 'Ahorro' ? 58 : 0),
              'bajo': bajo,
              'optimo': optimo,
              'alto': alto,
              'excesivo': excesivo,
              'sin_referencia': sub == 'Ahorro' ? 58 : 0,
            },
        ],
        periodoPropio: {'desde': dia(ayer), 'hasta': dia(ayer)},
      ),
      ind(
        'I8',
        'Retención y logros',
        '¿Siguen activos a los 30 días quienes ganaron un logro en sus primeras 2 semanas?',
        'barras',
        'logro_usuario y resumen_diario (vía ETL)',
        {'x': 'Usuarios', 'y': '% activos en su cuarta semana'},
        [
          {'etiqueta': 'Con logros', 'valor': 82.0, 'n': 611},
          {'etiqueta': 'Sin logros', 'valor': 64.5, 'n': 287},
        ],
      ),
    ],
    'etl': {
      'version': '0.3.0',
      'completa': false,
      'duracion_s': 118.4,
      'graficas': [for (var i = 1; i <= 8; i++) 'I$i.png'],
    },
  };
}

/// `GET /admin/cluster` del modo *fake*: nodo2 primario, nodo1 síncrona y nodo3 réplica (como el clúster real).
Map<String, dynamic> clusterDemo(DateTime ahora) => {
  'scope': 'kaizen',
  'en_linea': 3,
  'total': 3,
  'primario': 'nodo2',
  'nodos': [
    {'nombre': 'nodo1', 'rol': 'sincrona', 'estado': 'streaming', 'timeline': 11, 'retraso_bytes': 0},
    {'nombre': 'nodo2', 'rol': 'primario', 'estado': 'running', 'timeline': 11, 'retraso_bytes': null},
    {'nombre': 'nodo3', 'rol': 'replica', 'estado': 'streaming', 'timeline': 11, 'retraso_bytes': 0},
  ],
  'consultado_en': ahora.toUtc().toIso8601String(),
};
