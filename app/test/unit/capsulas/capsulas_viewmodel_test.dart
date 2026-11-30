import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/data/services/fotos/servicio_fotos.dart';
import 'package:kaizen/data/sync/monitor_conexion.dart';
import 'package:kaizen/domain/models/capsula.dart';
import 'package:kaizen/ui/capsulas/view_models/capsulas_viewmodel.dart';
import 'package:kaizen/utils/result.dart';
import 'package:kaizen/utils/validadores.dart';

/// Miércoles 25-nov-2026. Daniela tiene 3 cápsulas: "Tomar agua" lista (21 de 7), "Ejercicio" 8 de 66 y
/// "Dormir 7 h" 2 de 7; Nico (u-nuevo) no tiene hábitos.
final DateTime _ahora = DateTime(2026, 11, 25, 9, 30);

void main() {
  late DatosDemo datos;
  late MonitorConexionManual red;
  late ServicioFotosEnMemoria fotos;
  late Dependencias d;

  CapsulasViewModel crear({String usuario = 'u-demo', String? habito, int? objetivo}) {
    datos.usuarioActual = usuario;
    return CapsulasViewModel(
      capsulas: d.capsulas,
      habitos: d.habitos,
      fotos: fotos,
      reloj: () => _ahora,
      habitoFijo: habito,
      objetivoInicial: objetivo,
    );
  }

  String idDe(String usuario, String nombre) =>
      datos.habitos.values.firstWhere((h) => h.usuarioId == usuario && h.nombre == nombre).id;

  Future<bool> siExplica() async => true;
  Future<bool> noExplica() async => false;

  setUp(() {
    datos = DatosDemo(reloj: () => _ahora);
    red = MonitorConexionManual();
    fotos = ServicioFotosEnMemoria(disponible: true);
    d = Dependencias.fake(datos: datos, monitor: red, fotos: fotos);
  });
  tearDown(() => d.base.close());

  group('carga', () {
    test('lista ordenada: la lista para abrir, luego la que menos le falta; hábitos activos por prioridad', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.cargar.completado, isTrue);
      expect([for (final c in vm.capsulas) c.habitoNombre], ['Tomar agua', 'Dormir 7 h', 'Ejercicio']);
      expect([for (final c in vm.capsulas) c.faltan], [0, 5, 58]);
      expect(vm.habitos.first.nombre, 'Ejercicio', reason: 'prioridad alta primero');
      expect(vm.habito?.nombre, 'Ejercicio', reason: 'sin hábito fijo se elige el primero');
      expect(vm.objetivo, CapsulasViewModel.objetivoPorOmision);
      expect(vm.puedeSellar, isFalse, reason: 'falta el mensaje');
    });

    test('desde "crear hábito con cápsula": el hábito y el objetivo ya vienen elegidos', () async {
      final vm = crear(habito: idDe('u-demo', 'Leer'), objetivo: 66);
      await vm.cargar.ejecutar();
      expect((vm.habito?.nombre, vm.objetivo, vm.habitoNoEncontrado), ('Leer', 66, false));
      vm.elegirHabito(idDe('u-demo', 'Ejercicio'));
      expect(vm.habito?.nombre, 'Ejercicio', reason: 'se puede cambiar, aunque la pantalla no muestra el selector');
    });

    test('un objetivo inválido en la ruta (21) se ignora; un hábito que no está, se avisa', () async {
      final vm = crear(habito: 'no-existe', objetivo: 21);
      await vm.cargar.ejecutar();
      expect(vm.objetivo, 30);
      expect(vm.habito, isNull);
      expect(vm.habitoNoEncontrado, isTrue);
      vm.mensaje = 'Hola';
      expect(vm.puedeSellar, isFalse);
    });

    test('sin hábitos ni cápsulas (cuenta nueva)', () async {
      final vm = crear(usuario: 'u-nuevo');
      await vm.cargar.ejecutar();
      expect(vm.habitos, isEmpty);
      expect(vm.capsulas, isEmpty);
      expect(vm.habito, isNull);
    });

    test('sin conexión: la lista sale de la copia local (filtrada) y los hábitos de su copia', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      red.hayRed = false;
      final otra = crear();
      await otra.cargar.ejecutar();
      expect(otra.cargar.completado, isTrue);
      expect(otra.capsulas, hasLength(3));
      expect((await d.capsulas.listar(estado: EstadoCapsula.abierta)).valorONulo, isEmpty);
    });

    test('sin conexión y sin copia: el error de red', () async {
      red.hayRed = false;
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.cargar.error?.tipo, TipoError.sinConexion);
    });
  });

  group('sellar', () {
    test('mensaje de 1 a 500 caracteres (un emoji o una "ñ" cuentan como uno): el contador y el error', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(vm.errorMensaje, isNull, reason: 'sin escribir no se marca error');
      vm.mensaje = 'Año 😀';
      expect((vm.caracteresMensaje, vm.maximoCaracteres), (5, 500));
      vm.mensaje = '😀' * 500;
      expect((vm.caracteresMensaje, vm.errorMensaje, vm.puedeSellar), (500, null, true));
      vm.mensaje = '${'😀' * 500}a';
      expect((vm.caracteresMensaje, vm.errorMensaje, vm.puedeSellar), (501, ErrorValidacion.mensajeMuyLargo, false));
      vm.mensaje = '   ';
      expect((vm.errorMensaje, vm.puedeSellar), (ErrorValidacion.requerido, false));
    });

    test('solo 7, 30 o 66', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      vm.elegirObjetivo(21);
      expect(vm.objetivo, 30);
      vm.elegirObjetivo(7);
      expect(vm.objetivo, 7);
    });

    test('sellar sin foto: la nueva cápsula entra a la lista y el formulario queda limpio', () async {
      final vm = crear(habito: idDe('u-demo', 'Leer'), objetivo: 7);
      await vm.cargar.ejecutar();
      vm.mensaje = '  Sigue leyendo.  ';
      await vm.sellar.ejecutar();
      final c = vm.sellar.resultado!.valorONulo!;
      expect((c.habitoNombre, c.rachaObjetivo, c.progreso, c.tieneFoto), ('Leer', 7, 0, false));
      expect(datos.capsulas[c.id]!.mensaje, 'Sigue leyendo.', reason: 'se manda sin espacios al inicio ni al final');
      expect(vm.capsulas.map((x) => x.id), contains(c.id));
      expect((vm.mensaje, vm.puedeSellar), ('', false));
    });

    test('con foto: el servidor solo sabe tiene_foto; la foto toma el id y su ruta queda en la base local', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(await vm.agregarFoto(FuenteFoto.camara, explicar: siExplica), ResultadoFoto.agregada);
      expect(vm.tieneFoto, isTrue);
      expect(vm.vistaFoto, isNotNull);
      expect(fotos.archivos.keys.single, startsWith('capsulas/pendiente-'));
      vm.mensaje = 'Con foto';
      await vm.sellar.ejecutar();
      final c = vm.sellar.resultado!.valorONulo!;
      expect(c.tieneFoto, isTrue);
      expect(datos.capsulas[c.id]!.tieneFoto, isTrue);
      final ruta = ServicioFotosEnMemoria.rutaDe(c.id);
      expect(fotos.archivos.keys, [ruta], reason: 'la pendiente se movió');
      expect(await d.almacenLocal.fotoCapsula(c.id), ruta);
      expect(await d.capsulas.foto(c.id), ruta);
      expect((vm.tieneFoto, vm.vistaFoto), (false, null));
    });

    test('si el servidor no contesta, la foto y el mensaje se quedan para reintentar', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      await vm.agregarFoto(FuenteFoto.galeria, explicar: siExplica);
      vm.mensaje = 'Sin red';
      red.hayRed = false;
      await vm.sellar.ejecutar();
      expect(vm.sellar.error?.tipo, TipoError.sinConexion);
      expect((vm.mensaje, vm.tieneFoto, fotos.archivos.length), ('Sin red', true, 1));
      red.hayRed = true;
      await vm.sellar.ejecutar();
      expect(vm.sellar.completado, isTrue);
    });
  });

  group('foto y permisos (servicio simulado)', () {
    test('permiso por pedir: primero la explicación y después el sistema', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      expect(await vm.agregarFoto(FuenteFoto.camara, explicar: noExplica), ResultadoFoto.cancelada);
      expect(fotos.permisosPedidos, 0, reason: 'si no quiso tras la explicación, no se pide al sistema');
      expect(await vm.agregarFoto(FuenteFoto.camara, explicar: siExplica), ResultadoFoto.agregada);
      expect(fotos.permisosPedidos, 1);
      expect(
        await vm.agregarFoto(FuenteFoto.camara, explicar: noExplica),
        ResultadoFoto.agregada,
        reason: 'ya concedido: no se vuelve a explicar',
      );
      expect(fotos.archivos, hasLength(1), reason: 'la foto anterior se reemplaza');
    });

    test('negado: avisa y no hay foto; negado para siempre: ofrece los Ajustes', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      fotos.respuestaAlPedir = PermisoFoto.porPedir;
      expect(await vm.agregarFoto(FuenteFoto.camara, explicar: siExplica), ResultadoFoto.sinPermiso);
      fotos.respuestaAlPedir = PermisoFoto.negadoParaSiempre;
      expect(await vm.agregarFoto(FuenteFoto.camara, explicar: siExplica), ResultadoFoto.negadoParaSiempre);
      expect(await vm.agregarFoto(FuenteFoto.camara, explicar: siExplica), ResultadoFoto.negadoParaSiempre);
      expect(fotos.permisosPedidos, 2, reason: 'negado para siempre ya no se pide');
      await vm.abrirAjustes();
      expect((fotos.ajustesAbiertos, vm.tieneFoto), (1, false));
    });

    test('cancelar la cámara no deja foto; quitarla la borra; al salir sin sellar también', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      fotos.permisoInicial = PermisoFoto.concedido;
      fotos.cancelar = true;
      expect(await vm.agregarFoto(FuenteFoto.galeria, explicar: siExplica), ResultadoFoto.cancelada);
      fotos.cancelar = false;
      await vm.agregarFoto(FuenteFoto.galeria, explicar: siExplica);
      await vm.quitarFoto();
      expect(vm.tieneFoto, isFalse);
      expect(fotos.archivos, isEmpty);
      await vm.agregarFoto(FuenteFoto.galeria, explicar: siExplica);
      vm.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(fotos.archivos, isEmpty, reason: 'una foto que no se selló no se queda');
    });

    test('en escritorio y web no hay cámara ni galería', () async {
      final sinFotos = ServicioFotosEnMemoria();
      datos.usuarioActual = 'u-demo';
      final vm = CapsulasViewModel(capsulas: d.capsulas, habitos: d.habitos, fotos: sinFotos, reloj: () => _ahora);
      await vm.cargar.ejecutar();
      expect(vm.fotosDisponibles, isFalse);
      expect(await vm.agregarFoto(FuenteFoto.camara, explicar: siExplica), ResultadoFoto.cancelada);
      expect(sinFotos.permisosPedidos, 0);
    });
  });

  group('abrir', () {
    test('la lista: muestra el mensaje y pasa a abierta (al final de la lista)', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      final agua = vm.capsulas.first;
      await vm.abrir.ejecutar(agua.id);
      final leida = vm.leida!;
      expect(leida.mensaje, startsWith('Si estás leyendo esto, sí pudiste.'));
      expect(leida.capsula.estado, EstadoCapsula.abierta);
      expect(leida.foto, isNull);
      expect(vm.capsulas.last.id, agua.id);
      expect(
        (await d.capsulas.listar(estado: EstadoCapsula.abierta)).valorONulo!.single.id,
        agua.id,
        reason: 'la copia local también cambió',
      );
      vm.cerrarLeida();
      expect(vm.leida, isNull);
    });

    test('antes de tiempo: 409 capsula-sellada con "Racha X de Y"', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      final dormir = vm.capsulas.firstWhere((c) => c.habitoNombre == 'Dormir 7 h');
      await vm.abrir.ejecutar(dormir.id);
      final error = vm.abrir.error!;
      expect((error.tipo, error.status, error.problema?.detail), (TipoError.capsulaSellada, 409, 'Racha 2 de 7'));
      expect(vm.leida, isNull);
    });

    test('con foto en este teléfono: la muestra; abrirla otra vez da el mismo mensaje', () async {
      final vm = crear(habito: idDe('u-demo', 'Tomar agua'), objetivo: 7);
      await vm.cargar.ejecutar();
      await vm.agregarFoto(FuenteFoto.camara, explicar: siExplica);
      vm.mensaje = 'Una semana más';
      await vm.sellar.ejecutar();
      final id = vm.sellar.resultado!.valorONulo!.id;
      // Siete días después, con la racha completa desde que se selló.
      datos.capsulas[id]!.estado = EstadoCapsula.abierta;
      datos.capsulas[id]!.abiertaEn = _ahora;
      await vm.cargar.ejecutar();
      await vm.abrir.ejecutar(id);
      expect(vm.leida!.mensaje, 'Una semana más');
      expect(vm.leida!.foto, isNotNull);
      await vm.abrir.ejecutar(id);
      expect(vm.abrir.resultado, isA<Exito<CapsulaLeida>>());
    });

    test('sin conexión no se puede abrir (el mensaje nunca se guarda en el teléfono)', () async {
      final vm = crear();
      await vm.cargar.ejecutar();
      red.hayRed = false;
      await vm.abrir.ejecutar(vm.capsulas.first.id);
      expect(vm.abrir.error?.tipo, TipoError.sinConexion);
      expect(await d.base.select(d.base.capsulas).get(), isEmpty, reason: 'la tabla local nunca guarda el mensaje');
    });
  });
}
