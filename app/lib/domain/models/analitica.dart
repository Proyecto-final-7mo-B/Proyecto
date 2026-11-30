/// `GET /admin/analitica` (contrato v1.8, §6.10): lo que el ETL del HomeLab dejó en MongoDB (`panel_admin`) — el
/// resumen del día, los indicadores I1–I8 y cómo le fue a la última corrida. La API lo devuelve **tal cual**, así que
/// la lectura es tolerante: campos que falten o vengan en `null` no truenan (los grupos con menos de 5 usuarios se
/// omiten y `nota` lo explica).
///
/// También `GET /admin/cluster` (v1.10): el estado del clúster de Patroni, sin IPs.
library;

import 'conversores.dart';

double? _num(Object? v) => v is num ? v.toDouble() : null;
int _entero(Object? v) => v is num ? v.toInt() : 0;
DateTime? _instante(Object? v) => v is String ? DateTime.tryParse(v)?.toUtc() : null;
DateTime? _dia(Object? v) {
  if (v is! String || v.length < 10) {
    return null;
  }
  try {
    return FechaConverter.desdeTexto(v.substring(0, 10));
  } on FormatException {
    return null;
  }
}

/// Una región en el resumen del día.
class RegionAnalitica {
  const RegionAnalitica({
    required this.region,
    required this.registrados,
    required this.usuariosActivos,
    this.cumplimiento,
  });

  factory RegionAnalitica.fromJson(Map<String, dynamic> j) => RegionAnalitica(
    region: j['region'] as String? ?? '',
    registrados: _entero(j['registrados']),
    usuariosActivos: _entero(j['usuarios_activos']),
    cumplimiento: _num(j['cumplimiento']),
  );

  final String region;
  final int registrados;
  final int usuariosActivos;
  final double? cumplimiento;
}

/// `resumen`: los números del último día completo.
class ResumenAnalitica {
  const ResumenAnalitica({
    required this.dia,
    required this.usuariosRegistrados,
    required this.usuariosActivos,
    required this.habitosActivos,
    required this.checkins7d,
    required this.senales7d,
    required this.capsulasSelladas,
    required this.logrosOtorgados,
    required this.porRegion,
    this.variacion,
    this.cumplimientoGlobal,
  });

  factory ResumenAnalitica.fromJson(Map<String, dynamic> j) => ResumenAnalitica(
    dia: _dia(j['dia']),
    usuariosRegistrados: _entero(j['usuarios_registrados']),
    usuariosActivos: _entero(j['usuarios_activos']),
    variacion: _num(j['variacion']),
    cumplimientoGlobal: _num(j['cumplimiento_global']),
    habitosActivos: _entero(j['habitos_activos']),
    checkins7d: _entero(j['checkins_7d']),
    senales7d: _entero(j['senales_7d']),
    capsulasSelladas: _entero(j['capsulas_selladas']),
    logrosOtorgados: _entero(j['logros_otorgados']),
    porRegion: [
      for (final r in j['por_region'] as List<dynamic>? ?? const [])
        RegionAnalitica.fromJson(r as Map<String, dynamic>),
    ],
  );

  final DateTime? dia;
  final int usuariosRegistrados;
  final int usuariosActivos;
  final double? variacion;
  final double? cumplimientoGlobal;
  final int habitosActivos;
  final int checkins7d;
  final int senales7d;
  final int capsulasSelladas;
  final int logrosOtorgados;
  final List<RegionAnalitica> porRegion;
}

/// Un indicador (I1–I8). `series` se queda como mapas: cada `grafica` tiene sus campos (tabla del contrato §6.10).
class IndicadorAnalitica {
  const IndicadorAnalitica({
    required this.codigo,
    required this.titulo,
    required this.grafica,
    required this.series,
    this.pregunta,
    this.origen,
    this.datosSinteticos = false,
    this.desde,
    this.hasta,
    this.ejes = const {},
    this.nota,
  });

  factory IndicadorAnalitica.fromJson(Map<String, dynamic> j) {
    final periodo = j['periodo'] as Map<String, dynamic>? ?? const {};
    return IndicadorAnalitica(
      codigo: j['codigo'] as String? ?? '',
      titulo: j['titulo'] as String? ?? '',
      pregunta: j['pregunta'] as String?,
      grafica: j['grafica'] as String? ?? '',
      origen: j['origen'] as String?,
      datosSinteticos: j['datos_sinteticos'] as bool? ?? false,
      desde: _dia(periodo['desde']),
      hasta: _dia(periodo['hasta']),
      ejes: {
        for (final e in (j['ejes'] as Map<String, dynamic>? ?? const {}).entries)
          if (e.value is String) e.key: e.value as String,
      },
      series: [for (final s in j['series'] as List<dynamic>? ?? const []) s as Map<String, dynamic>],
      nota: j['nota'] as String?,
    );
  }

  final String codigo;
  final String titulo;
  final String? pregunta;

  /// `lineas`, `boxplot`, `barras`, `barras_agrupadas`, `mapa_calor` o `barras_apiladas`.
  final String grafica;
  final String? origen;
  final bool datosSinteticos;
  final DateTime? desde;
  final DateTime? hasta;
  final Map<String, String> ejes;
  final List<Map<String, dynamic>> series;

  /// Por qué falta un grupo o la serie está vacía (k ≥ 5).
  final String? nota;

  /// Un número de una fila de la serie (`null` si falta o no es número).
  static double? valor(Map<String, dynamic> fila, String campo) => _num(fila[campo]);
}

/// `etl`: cómo le fue a la última corrida.
class CorridaEtl {
  const CorridaEtl({this.version, this.completa, this.duracionS, this.graficas = const []});

  factory CorridaEtl.fromJson(Map<String, dynamic> j) => CorridaEtl(
    version: j['version'] as String?,
    completa: j['completa'] as bool?,
    duracionS: _num(j['duracion_s']),
    graficas: [for (final g in j['graficas'] as List<dynamic>? ?? const []) '$g'],
  );

  final String? version;

  /// `true` si recalculó todo el historial (una vez al día); `false` si solo los últimos días.
  final bool? completa;
  final double? duracionS;
  final List<String> graficas;
}

class PanelAnalitica {
  const PanelAnalitica({
    required this.generadoEn,
    required this.resumen,
    required this.indicadores,
    this.proximaCorrida,
    this.datosSinteticos = false,
    this.etl,
  });

  factory PanelAnalitica.fromJson(Map<String, dynamic> j) => PanelAnalitica(
    generadoEn: _instante(j['generado_en']),
    proximaCorrida: _instante(j['proxima_corrida']),
    datosSinteticos: j['datos_sinteticos'] as bool? ?? false,
    resumen: ResumenAnalitica.fromJson(j['resumen'] as Map<String, dynamic>? ?? const {}),
    indicadores: [
      for (final i in j['indicadores'] as List<dynamic>? ?? const [])
        IndicadorAnalitica.fromJson(i as Map<String, dynamic>),
    ],
    etl: j['etl'] is Map<String, dynamic> ? CorridaEtl.fromJson(j['etl'] as Map<String, dynamic>) : null,
  );

  final DateTime? generadoEn;
  final DateTime? proximaCorrida;
  final bool datosSinteticos;
  final ResumenAnalitica resumen;
  final List<IndicadorAnalitica> indicadores;
  final CorridaEtl? etl;

  IndicadorAnalitica? indicador(String codigo) => indicadores.where((i) => i.codigo == codigo).firstOrNull;
}

/// Rol de un nodo en `GET /admin/cluster`.
enum RolNodo {
  primario,
  sincrona,
  replica;

  static RolNodo desde(String? v) => switch (v) {
    'primario' => primario,
    'sincrona' => sincrona,
    _ => replica,
  };
}

class NodoCluster {
  const NodoCluster({required this.nombre, required this.rol, required this.estado, this.timeline, this.retrasoBytes});

  factory NodoCluster.fromJson(Map<String, dynamic> j) => NodoCluster(
    nombre: j['nombre'] as String? ?? '',
    rol: RolNodo.desde(j['rol'] as String?),
    estado: j['estado'] as String? ?? '',
    timeline: (j['timeline'] as num?)?.toInt(),
    retrasoBytes: (j['retraso_bytes'] as num?)?.toInt(),
  );

  final String nombre;
  final RolNodo rol;

  /// `running`, `streaming`, `stopped`…
  final String estado;
  final int? timeline;
  final int? retrasoBytes;

  /// En línea: `running` (primario) o `streaming` (réplicas).
  bool get enLinea => estado == 'running' || estado == 'streaming';
}

class EstadoCluster {
  const EstadoCluster({
    required this.enLinea,
    required this.total,
    required this.nodos,
    this.primario,
    this.consultadoEn,
  });

  factory EstadoCluster.fromJson(Map<String, dynamic> j) => EstadoCluster(
    enLinea: _entero(j['en_linea']),
    total: _entero(j['total']),
    primario: j['primario'] as String?,
    nodos: [for (final n in j['nodos'] as List<dynamic>? ?? const []) NodoCluster.fromJson(n as Map<String, dynamic>)],
    consultadoEn: _instante(j['consultado_en']),
  );

  final int enLinea;
  final int total;
  final String? primario;
  final List<NodoCluster> nodos;
  final DateTime? consultadoEn;
}
