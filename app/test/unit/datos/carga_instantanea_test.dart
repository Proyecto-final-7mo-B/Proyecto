import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/data/repositories/cache.dart';
import 'package:kaizen/data/repositories/capsulas/capsulas_repository_api.dart';
import 'package:kaizen/data/repositories/habitos/habitos_repository_api.dart';
import 'package:kaizen/data/services/almacen_seguro.dart';
import 'package:kaizen/data/services/api/cliente_api.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/data/services/api/interceptor_zona_horaria.dart';
import 'package:kaizen/data/services/gestor_tokens.dart';
import 'package:kaizen/ui/habitos/view_models/habitos_viewmodel.dart';
import 'package:kaizen/utils/command.dart';
import 'package:kaizen/utils/copia_previa.dart';
import 'package:kaizen/utils/result.dart';

import '../../helpers/adaptador_falso.dart';

Map<String, Object?> _habito(String id, String nombre) => {
  'id': id,
  'nombre': nombre,
  'unidad': 'min',
  'meta': 10,
  'nivel': 3,
  'categoria': {'id': 'c1', 'clave': 'educacion', 'nombre': 'Educación', 'color': '#2563EB', 'icono': 'school'},
  'subcategoria': {'id': 's1', 'clave': 'lectura', 'nombre': 'Lectura', 'icono': 'menu_book', 'sentido': 'aumentar'},
  'prioridad': 2,
  'intencion': null,
  'frecuencia': {'tipo': 'diaria', 'dias_semana': null, 'veces_semana': null},
  'escalera_activa': true,
  'activo': true,
  'fecha_creacion': '2026-09-01T14:00:00Z',
  'racha': {'actual': 5, 'maxima': 12, 'ultima_fecha': '2026-11-22'},
  'hoy': null,
};

/// Carga instantánea: la pantalla muestra lo guardado al momento y se actualiza cuando responde el servidor.
void main() {
  late AdaptadorFalso red;
  late GestorTokens tokens;
  late ClienteApi api;

  setUp(() {
    red = AdaptadorFalso((_) => const RespuestaFalsa(200, {'n': 1}));
    tokens = GestorTokens(AlmacenEnMemoria());
    api = ClienteApi(
      baseUrl: 'https://api.prueba/api/v1',
      tokens: tokens,
      zonaHoraria: ProveedorZonaHoraria(respaldo: 'UTC', leerDelSistema: () async => 'UTC'),
      adaptador: red,
      esperar: (_) async {},
    );
  });

  Future<Result<int>> leer(String ruta, {Map<String, dynamic>? parametros}) =>
      api.get(ruta, (d) => (d as Map<String, dynamic>)['n'] as int, parametros: parametros);

  group('memoria del cliente de la API', () {
    test('en la copia ningún GET sale a la red: responde la última respuesta de la sesión', () async {
      expect((await leer('/logros')).valorONulo, 1);
      expect(red.peticiones, hasLength(1));
      red.responder = (_) => const RespuestaFalsa(200, {'n': 2});

      expect((await desdeLaCopia(() => leer('/logros'))).valorONulo, 1, reason: 'la copia, no el servidor');
      expect(red.peticiones, hasLength(1), reason: 'sin red');
      expect((await leer('/logros')).valorONulo, 2, reason: 'fuera de la copia, el servidor');
      expect((await desdeLaCopia(() => leer('/logros'))).valorONulo, 2, reason: 'y la memoria se actualiza');
    });

    test('los parámetros son parte de la clave (en cualquier orden); sin copia, sinConexion', () async {
      await leer('/progreso', parametros: {'periodo': 'semana', 'fecha': '2026-11-30'});
      final igual = await desdeLaCopia(
        () => leer('/progreso', parametros: {'fecha': '2026-11-30', 'periodo': 'semana'}),
      );
      expect(igual.valorONulo, 1);
      final otra = await desdeLaCopia(() => leer('/progreso', parametros: {'periodo': 'mes', 'fecha': '2026-11-30'}));
      expect(otra.errorONulo?.tipo, TipoError.sinConexion);
      expect(red.peticiones, hasLength(1));
    });

    test('en la copia las escrituras no salen (ni se recuerdan)', () async {
      final r = await desdeLaCopia(() => api.post('/registros', ClienteApi.sinCuerpo, datos: {'x': 1}));
      expect(r.errorONulo?.tipo, TipoError.sinConexion);
      expect(red.peticiones, isEmpty);
      await api.post('/registros', ClienteApi.sinCuerpo, datos: {'x': 1});
      expect(api.enMemoria, 0, reason: 'solo se recuerdan los GET');
    });

    test('al cerrar la sesión se olvida todo: otra cuenta nunca ve los datos de la anterior', () async {
      await leer('/habitos');
      expect(api.enMemoria, 1);
      await tokens.borrar();
      expect(api.enMemoria, 0);
      expect((await desdeLaCopia(() => leer('/habitos'))).esExito, isFalse);
    });

    test('guarda a lo más ${ClienteApi.maxMemoria} respuestas; descarta la menos usada', () async {
      for (var i = 0; i <= ClienteApi.maxMemoria; i++) {
        await leer('/r$i');
      }
      expect(api.enMemoria, ClienteApi.maxMemoria);
      expect((await desdeLaCopia(() => leer('/r0'))).esExito, isFalse, reason: 'la más vieja se fue');
      expect((await desdeLaCopia(() => leer('/r1'))).esExito, isTrue);
    });
  });

  group('leerConCache en la copia', () {
    test('prefiere la memoria; si no hay, la copia local; nunca guarda ni reporta la red', () async {
      var guardadas = 0;
      final reportes = <bool>[];
      Future<Result<int>> leerCon(Future<Result<int>> Function() remoto, int? local) => leerConCache<int>(
        remoto: remoto,
        guardar: (_) async => guardadas++,
        local: () async => local,
        reportar: reportes.add,
      );

      final deMemoria = await desdeLaCopia(() => leerCon(() async => const Result.exito(7), 3));
      expect(deMemoria.valorONulo, 7);
      final deLaBase = await desdeLaCopia(
        () => leerCon(() async => const Result.fallo(ErrorApp(TipoError.sinConexion)), 3),
      );
      expect(deLaBase.valorONulo, 3);
      final sinNada = await desdeLaCopia(
        () => leerCon(() async => const Result.fallo(ErrorApp(TipoError.sinConexion)), null),
      );
      expect(sinNada.esExito, isFalse);
      expect(guardadas, 0);
      expect(reportes, isEmpty);
    });
  });

  group('Command0.ejecutarConCopia', () {
    test('corre la acción dos veces (copia y servidor) y solo guarda el resultado del servidor', () async {
      final vistas = <bool>[];
      final cmd = Command0<int>(() async {
        vistas.add(enCopiaPrevia);
        return enCopiaPrevia ? const Result.fallo(ErrorApp(TipoError.sinConexion)) : const Result.exito(5);
      });
      await cmd.ejecutarConCopia();
      expect(vistas, [true, false]);
      expect(cmd.resultado?.valorONulo, 5);
      expect(cmd.ejecutando, isFalse);
    });
  });

  test(
    'Hábitos: al volver a la pestaña se ve la lista al momento y se actualiza cuando responde el servidor',
    () async {
      var nombre = 'Leer';
      Completer<void>? servidor;
      red.responder = (p) async {
        await servidor?.future;
        return p.path.endsWith('/habitos')
            ? RespuestaFalsa(200, [_habito('h1', nombre)])
            : const RespuestaFalsa(200, <Object>[]);
      };
      HabitosViewModel crear() => HabitosViewModel(
        habitos: HabitosRepositoryApi(api),
        capsulas: CapsulasRepositoryApi(api),
        reloj: () => DateTime(2026, 11, 30, 10),
      );

      // Primera visita: no hay copia, espera al servidor.
      final primera = crear();
      await primera.cargar.ejecutarConCopia();
      expect(primera.visibles.map((h) => h.nombre), ['Leer']);

      // En el servidor cambió el nombre y ahora tarda.
      nombre = 'Leer 20 páginas';
      servidor = Completer<void>();
      final segunda = crear();
      final carga = segunda.cargar.ejecutarConCopia();
      await pumpEventQueue();
      expect(segunda.cargado, isTrue, reason: 'se ve al momento, sin esperar al servidor');
      expect(segunda.visibles.map((h) => h.nombre), ['Leer'], reason: 'la última copia');
      expect(segunda.cargar.ejecutando, isTrue, reason: 'y sigue preguntando al servidor');

      servidor.complete();
      await carga;
      expect(segunda.visibles.map((h) => h.nombre), ['Leer 20 páginas'], reason: 'se actualiza sola');
      expect(segunda.cargar.error, isNull);
    },
  );
}
