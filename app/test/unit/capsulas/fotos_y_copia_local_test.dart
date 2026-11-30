import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/services/fotos/fotos_plataforma.dart';
import 'package:kaizen/data/services/fotos/servicio_fotos.dart';
import 'package:kaizen/data/services/fotos/servicio_fotos_dispositivo.dart';
import 'package:kaizen/data/sync/monitor_conexion.dart';
import 'package:kaizen/domain/models/capsula.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  group('servicio de fotos', () {
    test('permisos del sistema → concedido, por pedir o negado para siempre', () {
      expect(ServicioFotosDispositivo.traducir(PermissionStatus.granted), PermisoFoto.concedido);
      expect(ServicioFotosDispositivo.traducir(PermissionStatus.limited), PermisoFoto.concedido);
      expect(ServicioFotosDispositivo.traducir(PermissionStatus.denied), PermisoFoto.porPedir);
      expect(ServicioFotosDispositivo.traducir(PermissionStatus.provisional), PermisoFoto.porPedir);
      expect(ServicioFotosDispositivo.traducir(PermissionStatus.permanentlyDenied), PermisoFoto.negadoParaSiempre);
      expect(ServicioFotosDispositivo.traducir(PermissionStatus.restricted), PermisoFoto.negadoParaSiempre);
    });

    test('cámara y galería solo en Android e iOS; en escritorio no hay', () {
      for (final (plataforma, telefono) in [
        (TargetPlatform.android, true),
        (TargetPlatform.iOS, true),
        (TargetPlatform.linux, false),
        (TargetPlatform.windows, false),
        (TargetPlatform.macOS, false),
      ]) {
        debugDefaultTargetPlatformOverride = plataforma;
        final s = crearServicioFotos();
        debugDefaultTargetPlatformOverride = null;
        expect(s.disponible, telefono, reason: plataforma.name);
        expect(s is ServicioFotosDispositivo, telefono, reason: plataforma.name);
      }
    });
  });

  group('copia local de cápsulas', () {
    late DatosDemo datos;
    late MonitorConexionManual red;
    late ServicioFotosEnMemoria fotos;
    late Dependencias d;

    setUp(() {
      datos = DatosDemo(reloj: () => DateTime(2026, 11, 25, 9, 30))..usuarioActual = 'u-demo';
      red = MonitorConexionManual();
      fotos = ServicioFotosEnMemoria(disponible: true);
      d = Dependencias.fake(datos: datos, monitor: red, fotos: fotos);
    });
    tearDown(() => d.base.close());

    test('al cerrar sesión se borra la base local; la foto se vuelve a encontrar por el id de la cápsula', () async {
      final h = datos.habitosDe('u-demo').first;
      final pendiente = (await fotos.tomar(FuenteFoto.camara))!;
      final c = (await d.capsulas.crear(
        NuevaCapsula(habitoId: h.id, mensaje: 'Hola', rachaObjetivo: 7, tieneFoto: true),
        rutaFoto: pendiente,
      )).valorONulo!;
      expect(await d.almacenLocal.fotoCapsula(c.id), ServicioFotosEnMemoria.rutaDe(c.id));
      await d.almacenLocal.borrarTodo();
      expect(await d.almacenLocal.fotoCapsula(c.id), isNull);
      expect(await d.capsulas.foto(c.id), ServicioFotosEnMemoria.rutaDe(c.id));
    });

    test('sellar exige servidor: sin red no se guarda nada local ni se mueve la foto', () async {
      final h = datos.habitosDe('u-demo').first;
      await d.capsulas.listar();
      final pendiente = (await fotos.tomar(FuenteFoto.galeria))!;
      red.hayRed = false;
      final r = await d.capsulas.crear(
        NuevaCapsula(habitoId: h.id, mensaje: 'Hola', rachaObjetivo: 7, tieneFoto: true),
        rutaFoto: pendiente,
      );
      expect(r.valorONulo, isNull);
      expect(fotos.archivos.keys, [pendiente]);
      expect(await d.base.select(d.base.capsulas).get(), isEmpty);
      expect((await d.capsulas.listar()).valorONulo, hasLength(3), reason: 'la copia sigue igual');
    });

    test('la copia nunca trae el mensaje', () async {
      await d.capsulas.listar();
      final json = await d.almacenLocal.leerJson('capsulas');
      expect(json.toString(), isNot(contains('Si estás leyendo esto')));
      expect(json.toString(), isNot(contains('mensaje')));
    });
  });
}
