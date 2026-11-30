// Exporta la analítica del modo fake (lib/data/fake/analitica_demo.dart) a JSON, para dibujar sus
// gráficas con el Matplotlib del backend (assets/graficas_demo/). Uso: dart run tool/exportar_analitica_demo.dart
import 'dart:convert';
import 'dart:io';

import 'package:kaizen/data/fake/analitica_demo.dart';

void main() {
  // El mismo "ahora" que las pruebas y las capturas (test/helpers/app.dart).
  final json = analiticaDemo(DateTime(2026, 11, 25, 9, 30));
  stdout.write(const JsonEncoder.withIndent('  ').convert(json));
}
