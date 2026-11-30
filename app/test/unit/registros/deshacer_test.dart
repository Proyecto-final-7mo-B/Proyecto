import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/repositories/registros/registros_repository_api.dart';
import 'package:kaizen/data/services/almacen_seguro.dart';
import 'package:kaizen/data/services/api/cliente_api.dart';
import 'package:kaizen/data/services/api/interceptor_zona_horaria.dart';
import 'package:kaizen/data/services/base_local/almacen_local.dart';
import 'package:kaizen/data/services/gestor_tokens.dart';
import 'package:kaizen/data/sync/monitor_conexion.dart';
import 'package:kaizen/domain/models/registro.dart';

import '../../helpers/adaptador_falso.dart';

/// Desmarcar = deshacer (contrato v1.9, §6.5): borra el check-in, el día vuelve a estar pendiente y no gasta el
/// protector. Antes la app mandaba `cumplido: false` ("no lo hice") y en la prueba contra nodo1 rompió rachas de 59 y
/// 31 días.
final DateTime _ahora = DateTime(2026, 11, 25, 9, 30);
final DateTime _hoy = DateTime.utc(2026, 11, 25);

void main() {
  group('API', () {
    test('DELETE /habitos/{h}/registros/{id} y el elemento "deshacer" del lote', () async {
      final red = AdaptadorFalso((_) => const RespuestaFalsa(200, {'id': 'r 1', 'racha_actual': 59}));
      final api = ClienteApi(
        baseUrl: 'https://api.prueba/api/v1',
        tokens: GestorTokens(AlmacenEnMemoria()),
        zonaHoraria: ProveedorZonaHoraria(respaldo: 'UTC', leerDelSistema: () async => 'UTC'),
        adaptador: red,
        esperar: (_) async {},
      );
      final repo = RegistrosRepositoryApi(api);
      final deshacer = NuevoRegistro.deshacer(id: 'r 1', habitoId: 'h 1', fecha: _hoy);
      final r = await repo.deshacer(deshacer);
      expect(r.valorONulo!.rachaActual, 59);
      expect(red.rutas.last, 'DELETE /habitos/h%201/registros/r%201');
      expect(deshacer.toJson(), {'id': 'r 1', 'habito_id': 'h 1', 'fecha': '2026-11-25', 'deshacer': true});
      expect(deshacer.toJson().keys, isNot(contains('cumplido')), reason: 'nunca cumplido: false');
      red.responder = (_) => const RespuestaFalsa(200, {
        'resultados': [
          {'id': 'r 1', 'estado': 'aceptado', 'racha_actual': 59},
        ],
      });
      await repo.registrarLote([deshacer]);
      final cuerpo = red.peticiones.last.data as Map<String, dynamic>;
      expect(cuerpo['registros'], [
        {'id': 'r 1', 'habito_id': 'h 1', 'fecha': '2026-11-25', 'deshacer': true},
      ]);
    });
  });

  group('con la capa local y el fake', () {
    late DatosDemo datos;
    late MonitorConexionManual red;
    late Dependencias d;

    String idDe(String nombre) => datos.habitosDe('u-demo').firstWhere((h) => h.nombre == nombre).id;

    setUp(() {
      datos = DatosDemo(reloj: () => _ahora)..usuarioActual = 'u-demo';
      red = MonitorConexionManual();
      d = Dependencias.fake(datos: datos, monitor: red);
      d.sincronizador.haySesion = () => true;
    });
    tearDown(() => d.base.close());

    Future<int> racha(String id) async => (await d.habitos.obtener(id, fecha: _hoy)).valorONulo!.racha.actual;

    test('marcar y deshacer deja la racha como estaba y el protector sin gastar', () async {
      final leer = idDe('Leer');
      final antes = await racha(leer);
      final protegidaAntes = (await d.habitos.obtener(leer, fecha: _hoy)).valorONulo!.racha.protegidaEstaSemana;
      const id = 'checkin-de-hoy';
      final r1 = await d.registros.registrar(
        NuevoRegistro(id: id, habitoId: leer, fecha: _hoy, cumplido: true, origen: OrigenRegistro.rapido),
      );
      expect(r1.valorONulo!.rachaActual, antes + 1);
      final r2 = await d.registros.deshacer(NuevoRegistro.deshacer(id: id, habitoId: leer, fecha: _hoy));
      expect(r2.valorONulo!.rachaActual, antes, reason: 'el día vuelve a pendiente, no a "no lo hice"');
      expect(datos.registros[leer]![_hoy], isNull);
      final h = (await d.habitos.obtener(leer, fecha: _hoy)).valorONulo!;
      expect((h.racha.actual, h.hoy!.registro, h.racha.protegidaEstaSemana), (antes, null, protegidaAntes));
      // Idempotente: reenviar el mismo "deshacer" responde igual.
      expect((await d.registros.deshacer(NuevoRegistro.deshacer(id: id, habitoId: leer, fecha: _hoy))).esExito, isTrue);
    });

    test('sin red: se encola como "deshacer", la pantalla ya lo ve pendiente y al volver la red se envía', () async {
      final agua = idDe('Tomar agua');
      await d.habitos.listar(fecha: _hoy); // la copia local de la lista, como al abrir Hoy
      final hoy = (await d.habitos.obtener(agua, fecha: _hoy)).valorONulo!;
      final id = hoy.hoy!.registro!.id;
      final antes = hoy.racha.actual;
      red.hayRed = false;
      final r = await d.registros.deshacer(NuevoRegistro.deshacer(id: id, habitoId: agua, fecha: _hoy));
      expect(r.valorONulo!.rachaActual, antes - 1, reason: 'racha estimada');
      final pendientes = await d.almacenLocal.pendientes();
      expect(pendientes.single.deshacer, isTrue);
      expect(pendientes.single.toJson()['deshacer'], isTrue);
      expect(await d.almacenLocal.registro(agua, _hoy), isNull, reason: 'se borró de la copia local');
      final sinRed = (await d.habitos.listar(fecha: _hoy)).valorONulo!.firstWhere((h) => h.id == agua);
      expect((sinRed.hoy!.registro, sinRed.racha.actual), (null, antes - 1));
      expect(datos.registros[agua]![_hoy], isNotNull, reason: 'el servidor aún no lo sabe');

      red.hayRed = true;
      expect(await d.sincronizador.sincronizar(), 1);
      expect(datos.registros[agua]![_hoy], isNull);
      expect(await d.almacenLocal.pendientes(), isEmpty);
      final conRed = (await d.habitos.listar(fecha: _hoy)).valorONulo!.firstWhere((h) => h.id == agua);
      expect((conRed.hoy!.registro, conRed.racha.actual), (null, antes - 1));
    });

    test('marcar sin red y desmarcar sin red: gana el último (un solo "deshacer" en la cola)', () async {
      final leer = idDe('Leer');
      red.hayRed = false;
      await d.registros.registrar(
        NuevoRegistro(id: 'x', habitoId: leer, fecha: _hoy, cumplido: true, origen: OrigenRegistro.rapido),
      );
      await d.registros.deshacer(NuevoRegistro.deshacer(id: 'x', habitoId: leer, fecha: _hoy));
      final cola = await d.almacenLocal.pendientes();
      expect(cola.single.deshacer, isTrue);
      expect(cola.single.id, 'x');
      red.hayRed = true;
      await d.sincronizador.sincronizar();
      expect(datos.registros[leer]?[_hoy], isNull);
    });

    test('si el servidor rechaza el "deshacer" (hábito de otro), se quita de la cola y vuelve el check-in', () async {
      final agua = idDe('Tomar agua');
      final id = (await d.habitos.obtener(agua, fecha: _hoy)).valorONulo!.hoy!.registro!.id;
      await d.habitos.registros(agua, desde: _hoy, hasta: _hoy); // la copia local del check-in de hoy
      datos.fallarSiguiente(DatosDemo.noEncontrado());
      final r = await d.registros.deshacer(NuevoRegistro.deshacer(id: id, habitoId: agua, fecha: _hoy));
      expect(r.errorONulo!.tipo.name, 'noEncontrado');
      expect(await d.almacenLocal.pendientes(), isEmpty);
      expect((await d.almacenLocal.registro(agua, _hoy))?.id, id, reason: 'regresa el que había');
    });

    test('el historial del hábito no muestra el día desmarcado sin conexión', () async {
      final agua = idDe('Tomar agua');
      final id = (await d.habitos.obtener(agua, fecha: _hoy)).valorONulo!.hoy!.registro!.id;
      red.hayRed = false;
      await d.registros.deshacer(NuevoRegistro.deshacer(id: id, habitoId: agua, fecha: _hoy));
      red.hayRed = true;
      d.sincronizador.haySesion = () => false; // aún no se envía
      final registros = (await d.habitos.registros(agua, desde: _hoy, hasta: _hoy)).valorONulo!;
      expect(registros, isEmpty);
      expect(AlmacenLocal.tipoDeshacer, 'deshacer');
    });
  });
}
