import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/utils/evidencia.dart';
import 'package:kaizen/config/dependencias.dart';
import 'package:kaizen/data/fake/datos_demo.dart';
import 'package:kaizen/data/repositories/admin/admin_repository_fake.dart';
import 'package:kaizen/data/services/api/errores_api.dart';
import 'package:kaizen/domain/models/categoria.dart';
import 'package:kaizen/domain/models/admin.dart';
import 'package:kaizen/domain/models/capsula.dart';
import 'package:kaizen/domain/models/escalera.dart';
import 'package:kaizen/domain/models/evidencia.dart';
import 'package:kaizen/domain/models/frecuencia.dart';
import 'package:kaizen/domain/models/habito.dart';
import 'package:kaizen/data/repositories/laboratorio/laboratorio_repository_fake.dart';
import 'package:kaizen/domain/models/laboratorio.dart';
import 'package:kaizen/domain/models/progreso.dart';
import 'package:kaizen/domain/models/registro.dart';
import 'package:kaizen/domain/models/sesion.dart';
import 'package:kaizen/domain/models/usuario.dart';
import 'package:kaizen/utils/paises_estados.dart';
import 'package:kaizen/utils/result.dart';

/// Los repositorios *fake* cumplen las mismas reglas que la base y responden los mismos errores del contrato.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Lunes 23-nov-2026, 18:00 (hora del dispositivo).
  DateTime reloj() => DateTime(2026, 11, 23, 18);
  final hoy = DateTime.utc(2026, 11, 23);

  late DatosDemo datos;
  late Dependencias d;

  TipoError? tipo(Result<Object?> r) => r.errorONulo?.tipo;

  Future<void> entrar(String correo) async {
    final r = await d.auth.entrar(email: correo, contrasena: DatosDemo.contrasenaDemo);
    expect(r.esExito, isTrue, reason: '$correo: $r');
  }

  setUp(() {
    datos = DatosDemo(reloj: reloj);
    d = Dependencias.fake(datos: datos);
  });

  group('auth', () {
    test('las 5 cuentas del poblador; correo sin importar mayúsculas', () async {
      final r = await d.auth.entrar(email: ' DEMO@kaizen.test ', contrasena: DatosDemo.contrasenaDemo);
      expect(r.valorONulo!.usuario.nombre, 'Daniela Demo');
      expect(r.valorONulo!.usuario.region, 'MX-NORTE');
      expect(
        (await d.auth.entrar(email: 'admin@kaizen.test', contrasena: DatosDemo.contrasenaDemo)).valorONulo!.usuario.rol,
        RolUsuario.admin,
      );
      expect(
        (await d.auth.entrar(
          email: 'latam@kaizen.test',
          contrasena: DatosDemo.contrasenaDemo,
        )).valorONulo!.usuario.region,
        'LATAM',
      );
      expect((await d.auth.entrar(email: 'nuevo@kaizen.test', contrasena: DatosDemo.contrasenaDemo)).esExito, isTrue);
    });

    test('mismo error exista o no la cuenta; suspendido solo con contraseña correcta', () async {
      expect(tipo(await d.auth.entrar(email: 'nadie@x.com', contrasena: 'x')), TipoError.credencialesInvalidas);
      expect(tipo(await d.auth.entrar(email: 'demo@kaizen.test', contrasena: 'x')), TipoError.credencialesInvalidas);
      expect(
        tipo(await d.auth.entrar(email: 'suspendido@kaizen.test', contrasena: 'x')),
        TipoError.credencialesInvalidas,
      );
      expect(
        tipo(await d.auth.entrar(email: 'suspendido@kaizen.test', contrasena: DatosDemo.contrasenaDemo)),
        TipoError.cuentaSuspendida,
      );
    });

    test('10 fallos bloquean 15 min (429 con Retry-After)', () async {
      for (var i = 0; i < 10; i++) {
        await d.auth.entrar(email: 'demo@kaizen.test', contrasena: 'mala');
      }
      final r = await d.auth.entrar(email: 'demo@kaizen.test', contrasena: DatosDemo.contrasenaDemo);
      expect(tipo(r), TipoError.cuentaBloqueada);
      expect(r.errorONulo!.reintentarEn, const Duration(minutes: 15));
    });

    test('registro: valida, asigna región con el catálogo y deja la sesión iniciada', () async {
      datos.catalogo = await CatalogoRegiones.cargar();
      SolicitudRegistro s({
        String email = 'ana@correo.com',
        String pais = 'MX',
        String? estado = 'CMX',
        bool aviso = true,
      }) => SolicitudRegistro(
        nombre: 'Ana',
        email: email,
        contrasena: 'una-contrasena-larga',
        pais: pais,
        estado: estado,
        aceptaAviso: aviso,
        consienteSenales: true,
      );
      final r = await d.auth.registrar(s());
      expect(r.valorONulo!.usuario.region, 'MX-CENTRO-SUR');
      expect(datos.usuarioActual, r.valorONulo!.usuario.id);
      expect(
        (await d.auth.registrar(s(email: 'b@x.com', pais: 'AR', estado: null))).valorONulo!.usuario.region,
        'LATAM',
      );
      expect(tipo(await d.auth.registrar(s(email: 'c@x.com', estado: null))), TipoError.regionInvalida);
      expect(tipo(await d.auth.registrar(s(email: 'c@x.com', pais: 'US', estado: null))), TipoError.regionInvalida);
      expect(tipo(await d.auth.registrar(s(email: 'DEMO@kaizen.test'))), TipoError.registroRechazado);
      final sinAviso = await d.auth.registrar(s(email: 'e@x.com', aviso: false));
      expect(tipo(sinAviso), TipoError.validacion);
      expect(sinAviso.errorONulo!.errorDe('acepta_aviso'), isNotNull);
      final corta = await d.auth.registrar(
        const SolicitudRegistro(
          nombre: '',
          email: 'malo',
          contrasena: 'corta',
          pais: 'MX',
          estado: 'JAL',
          aceptaAviso: true,
          consienteSenales: false,
        ),
      );
      expect(corta.errorONulo!.errores.map((e) => e.campo), containsAll(['nombre', 'email', 'contrasena']));
    });

    test('registro sin catálogo: México exige estado, fuera de México va sin estado', () async {
      SolicitudRegistro s(String email, String pais, String? estado) => SolicitudRegistro(
        nombre: 'Ana',
        email: email,
        contrasena: 'una-contrasena-larga',
        pais: pais,
        estado: estado,
        aceptaAviso: true,
        consienteSenales: false,
      );
      expect((await d.auth.registrar(s('a@x.com', 'MX', 'JAL'))).esExito, isTrue);
      expect((await d.auth.registrar(s('b@x.com', 'CO', null))).esExito, isTrue);
      expect(tipo(await d.auth.registrar(s('c@x.com', 'MX', null))), TipoError.regionInvalida);
      expect(tipo(await d.auth.registrar(s('e@x.com', 'CO', 'JAL'))), TipoError.regionInvalida);
    });

    test('renovar rota el token; reutilizar uno rotado revoca la familia', () async {
      final t1 = (await d.auth.entrar(email: 'demo@kaizen.test', contrasena: DatosDemo.contrasenaDemo)).valorONulo!;
      final t2 = (await d.auth.renovar(t1.tokenRenovacion)).valorONulo!;
      expect(t2.tokenRenovacion, isNot(t1.tokenRenovacion));
      expect(tipo(await d.auth.renovar(t1.tokenRenovacion)), TipoError.tokenReutilizado);
      expect(tipo(await d.auth.renovar(t2.tokenRenovacion)), TipoError.tokenInvalido, reason: 'familia revocada');
      expect(tipo(await d.auth.renovar('inventado')), TipoError.tokenInvalido);
    });

    test('un usuario suspendido no puede renovar; salir cierra la sesión', () async {
      final t = (await d.auth.entrar(email: 'demo@kaizen.test', contrasena: DatosDemo.contrasenaDemo)).valorONulo!;
      await d.auth.salir(t.tokenRenovacion);
      expect(datos.usuarioActual, isNull);
      expect(tipo(await d.auth.renovar(t.tokenRenovacion)), TipoError.tokenInvalido);
      final t2 = (await d.auth.entrar(email: 'latam@kaizen.test', contrasena: DatosDemo.contrasenaDemo)).valorONulo!;
      datos.usuarios['u-latam']!.suspendido = true;
      expect(tipo(await d.auth.renovar(t2.tokenRenovacion)), TipoError.cuentaSuspendida);
    });

    test('recuperar responde igual siempre; restablecer es de un solo uso y valida la contraseña', () async {
      expect((await d.auth.recuperar('nadie@x.com')).esExito, isTrue);
      expect(datos.ultimoTokenRecuperacion, isNull);
      expect((await d.auth.recuperar('demo@kaizen.test')).esExito, isTrue);
      final token = datos.ultimoTokenRecuperacion!;
      expect(tipo(await d.auth.restablecer(token: token, nueva: 'corta')), TipoError.validacion);
      expect((await d.auth.restablecer(token: token, nueva: 'otra-contrasena-larga')).esExito, isTrue);
      expect(tipo(await d.auth.restablecer(token: token, nueva: 'otra-contrasena-larga')), TipoError.enlaceInvalido);
      expect((await d.auth.entrar(email: 'demo@kaizen.test', contrasena: 'otra-contrasena-larga')).esExito, isTrue);
      expect(
        tipo(await d.auth.restablecer(token: 'inventado', nueva: 'otra-contrasena-larga')),
        TipoError.enlaceInvalido,
      );
    });
  });

  group('hábitos y check-ins', () {
    test('sin sesión: 401', () async {
      expect(tipo(await d.habitos.listar(fecha: hoy)), TipoError.tokenInvalido);
      expect(tipo(await d.categorias.listar()), TipoError.tokenInvalido);
    });

    test('Daniela ve los 5 hábitos del bosquejo de Hoy con sus rachas', () async {
      await entrar('demo@kaizen.test');
      final lista = (await d.habitos.listar(fecha: hoy)).valorONulo!;
      final porNombre = {for (final h in lista) h.nombre: h};
      expect(porNombre.keys, containsAll(['Tomar agua', 'Ejercicio', 'Leer', 'Estudiar inglés', 'Dormir 7 h']));
      expect(porNombre['Tomar agua']!.racha.actual, 21);
      expect(porNombre['Tomar agua']!.hoy!.cumplido, isTrue);
      expect(porNombre['Ejercicio']!.racha.actual, 8);
      expect(porNombre['Leer']!.racha.actual, 34);
      expect(porNombre['Leer']!.hoy!.cumplido, isFalse);
      expect(porNombre['Leer']!.nivel, 3);
      expect(porNombre['Estudiar inglés']!.escaleraActiva, isFalse);
      expect(porNombre['Estudiar inglés']!.hoy!.programado, isTrue, reason: 'lunes es día de L–V');
      final catalogo = (await d.categorias.listar()).valorONulo!;
      expect(catalogo.map((c) => c.clave), ['ejercicio', 'salud', 'educacion', 'bienestar', 'finanzas']);
      expect(catalogo.expand((c) => c.subcategorias), hasLength(22));
      expect(porNombre['Ejercicio']!.prioridad, Prioridad.alta);
      expect(porNombre['Ejercicio']!.evaluacion!.zona, ZonaEvidencia.optimo, reason: '210 min/semana (OMS 150–300)');
      expect(porNombre['Leer']!.evaluacion!.zona, ZonaEvidencia.bajo, reason: '70 min/semana < 210');
      expect(porNombre['Tomar agua']!.intencion, 'Después de lavarme los dientes');
    });

    test('la lista llega por prioridad y después por nombre (como la API)', () async {
      await entrar('demo@kaizen.test');
      final lista = (await d.habitos.listar(fecha: hoy)).valorONulo!;
      expect(lista.map((h) => h.nombre), ['Ejercicio', 'Dormir 7 h', 'Leer', 'Tomar agua', 'Estudiar inglés']);
    });

    test('meta excesiva: Repasar apuntes 300 min y su sugerencia de bajar por exceso', () async {
      await entrar('admin@kaizen.test');
      final apuntes = (await d.habitos.listar(fecha: hoy)).valorONulo!.firstWhere((h) => h.nombre == 'Repasar apuntes');
      expect(apuntes.evaluacion!.zona, ZonaEvidencia.excesivo);
      expect(apuntes.evaluacion!.metaSugerida, 240, reason: 'Ericsson: ≈4 h/día');
      final s = (await d.escalera.sugerencias()).valorONulo!.single;
      expect((s.motivo, s.metaPropuesta, s.cumplimiento14d), (MotivoSugerencia.excedeMaximo, 240, null));
      expect(s.cita, contains('Ericsson'));
    });

    test('?fecha= fuera de hoy ±1 da 422', () async {
      await entrar('demo@kaizen.test');
      expect(tipo(await d.habitos.listar(fecha: hoy.subtract(const Duration(days: 3)))), TipoError.fechaFueraDeRango);
    });

    test('check-in: sube la racha, es idempotente y reemplaza el del mismo día', () async {
      await entrar('demo@kaizen.test');
      final leer = (await d.habitos.listar(fecha: hoy)).valorONulo!.firstWhere((h) => h.nombre == 'Leer');
      final r = NuevoRegistro(
        id: 'chk-1',
        habitoId: leer.id,
        fecha: hoy,
        cumplido: true,
        origen: OrigenRegistro.manual,
      );
      expect((await d.registros.registrar(r)).valorONulo!.rachaActual, 35);
      expect((await d.registros.registrar(r)).valorONulo!.rachaActual, 35, reason: 'mismo id no duplica');
      final otro = NuevoRegistro(
        id: 'chk-2',
        habitoId: leer.id,
        fecha: hoy,
        cumplido: false,
        origen: OrigenRegistro.manual,
      );
      expect((await d.registros.registrar(otro)).valorONulo!.rachaActual, 34, reason: 'gana el último del día');
      expect(datos.registros[leer.id]![hoy]!.id, 'chk-2');
    });

    test('check-in: hábito ajeno 404, fecha futura 422, archivado 409', () async {
      await entrar('latam@kaizen.test');
      final ajeno = datos.habitos.values.firstWhere((h) => h.usuarioId == 'u-demo');
      NuevoRegistro r(String id, DateTime f) =>
          NuevoRegistro(id: 'x', habitoId: id, fecha: f, cumplido: true, origen: OrigenRegistro.manual);
      expect(tipo(await d.registros.registrar(r(ajeno.id, hoy))), TipoError.noEncontrado);
      final propio = datos.habitos.values.firstWhere((h) => h.usuarioId == 'u-latam');
      expect(
        tipo(await d.registros.registrar(r(propio.id, hoy.add(const Duration(days: 2))))),
        TipoError.fechaFueraDeRango,
      );
      expect(
        (await d.registros.registrar(r(propio.id, hoy.add(const Duration(days: 1))))).esExito,
        isTrue,
        reason: 'hoy+1 sí',
      );
      expect(
        (await d.registros.registrar(r(propio.id, hoy.subtract(const Duration(days: 20))))).esExito,
        isTrue,
        reason: 'días atrasados de la cola',
      );
      await d.habitos.actualizar(propio.id, const CambiosHabito(activo: false));
      expect(tipo(await d.registros.registrar(r(propio.id, hoy))), TipoError.habitoArchivado);
    });

    test('lote: cada elemento aparte (aceptados y rechazados)', () async {
      await entrar('demo@kaizen.test');
      final h = datos.habitos.values.firstWhere((h) => h.usuarioId == 'u-demo');
      final lote = await d.registros.registrarLote([
        NuevoRegistro(id: 'a', habitoId: h.id, fecha: hoy, cumplido: true, origen: OrigenRegistro.offline),
        NuevoRegistro(id: 'b', habitoId: 'no-existe', fecha: hoy, cumplido: true, origen: OrigenRegistro.offline),
      ]);
      final res = lote.valorONulo!.resultados;
      expect(res[0].aceptado, isTrue);
      expect(res[1].aceptado, isFalse);
      expect(res[1].error!.tipo, 'no-encontrado');
      final grande = [
        for (var i = 0; i < 101; i++)
          NuevoRegistro(id: '$i', habitoId: h.id, fecha: hoy, cumplido: true, origen: OrigenRegistro.offline),
      ];
      expect(tipo(await d.registros.registrarLote(grande)), TipoError.validacion);
    });

    test('crear y editar: subcategoría, unidad, rango, prioridad e intención; archivar expira la sugerencia', () async {
      await entrar('demo@kaizen.test');
      final meditacion = datos.subcategoriaPorClave('meditacion');
      final nuevo = NuevoHabito(
        nombre: 'Meditar',
        subcategoriaId: meditacion.id,
        frecuencia: const DiasSemana(96),
        meta: 5,
        unidad: 'min',
        prioridad: Prioridad.alta,
        intencion: 'Al despertar',
      );
      final h = (await d.habitos.crear(nuevo)).valorONulo!;
      expect(h.nivel, 1);
      expect(h.racha.actual, 0);
      expect(h.hoy!.programado, isFalse, reason: 'solo fines de semana');
      expect(h.categoria.clave, 'bienestar', reason: 'la categoría la fija la subcategoría');
      expect(h.subcategoria.clave, 'meditacion');
      expect(h.prioridad, Prioridad.alta);
      expect(h.intencion, 'Al despertar');
      expect(h.evaluacion!.zona, ZonaEvidencia.bajo, reason: '5 min < 10–20 recomendados');
      expect(
        tipo(
          await d.habitos.crear(
            NuevoHabito(nombre: '', subcategoriaId: meditacion.id, frecuencia: const Diaria(), meta: 0, unidad: ''),
          ),
        ),
        TipoError.validacion,
      );
      expect(
        tipo(
          await d.habitos.crear(
            NuevoHabito(nombre: 'X', subcategoriaId: meditacion.id, frecuencia: const Diaria(), meta: 3, unidad: 'km'),
          ),
        ),
        TipoError.unidadNoPermitida,
      );
      expect(
        tipo(
          await d.habitos.crear(
            NuevoHabito(
              nombre: 'X',
              subcategoriaId: meditacion.id,
              frecuencia: const Diaria(),
              meta: 700,
              unidad: 'min',
            ),
          ),
        ),
        TipoError.validacion,
        reason: 'fuera del rango de captura (1–600 min)',
      );
      final gratitud = datos.subcategoriaPorClave('gratitud');
      datos.desactivarSubcategoria(gratitud.id);
      expect(
        tipo(
          await d.habitos.crear(
            NuevoHabito(
              nombre: 'X',
              subcategoriaId: gratitud.id,
              frecuencia: const NPorSemana(1),
              meta: 1,
              unidad: 'registros',
            ),
          ),
        ),
        TipoError.subcategoriaInactiva,
      );
      expect(
        tipo(await d.habitos.actualizar(h.id, CambiosHabito(subcategoriaId: gratitud.id))),
        TipoError.subcategoriaInactiva,
      );
      expect(
        tipo(await d.habitos.actualizar(h.id, const CambiosHabito(nombre: 'Meditar 5', unidad: 'segundos'))),
        TipoError.unidadNoPermitida,
      );
      expect(tipo(await d.habitos.actualizar(h.id, CambiosHabito(nombre: 'x' * 61))), TipoError.validacion);
      final editado = (await d.habitos.actualizar(
        h.id,
        const CambiosHabito(nombre: 'Meditar 5', prioridad: Prioridad.baja, quitarIntencion: true),
      )).valorONulo!;
      expect((editado.nombre, editado.prioridad, editado.intencion), ('Meditar 5', Prioridad.baja, null));

      final leer = datos.habitos.values.firstWhere((x) => x.usuarioId == 'u-demo' && x.nombre == 'Leer');
      expect((await d.escalera.sugerencias()).valorONulo, hasLength(1));
      final archivado = (await d.habitos.actualizar(leer.id, const CambiosHabito(activo: false))).valorONulo!;
      expect(archivado.activo, isFalse);
      expect((await d.escalera.sugerencias()).valorONulo, isEmpty, reason: 'la pendiente expiró');
      expect((await d.habitos.listar(fecha: hoy)).valorONulo!.any((x) => x.id == leer.id), isFalse);
      expect((await d.habitos.listar(fecha: hoy, archivados: true)).valorONulo!.any((x) => x.id == leer.id), isTrue);
    });

    test('registros por rango y escalera de un hábito', () async {
      await entrar('demo@kaizen.test');
      final leer = datos.habitos.values.firstWhere((x) => x.usuarioId == 'u-demo' && x.nombre == 'Leer');
      final regs = (await d.habitos.registros(
        leer.id,
        desde: hoy.subtract(const Duration(days: 30)),
        hasta: hoy,
      )).valorONulo!;
      expect(regs, isNotEmpty);
      expect(regs.first.fecha.isBefore(regs.last.fecha), isTrue, reason: 'ordenados por fecha');
      expect(
        tipo(await d.habitos.registros(leer.id, desde: hoy, hasta: hoy.add(const Duration(days: 400)))),
        TipoError.validacion,
      );
      final e = (await d.habitos.escalera(leer.id)).valorONulo!;
      expect(e.niveles.map((n) => n.meta), [7, 8.5, 10]);
      expect(e.niveles.last.hasta, isNull);
      expect(e.sugerenciaPendiente!.metaPropuesta, 11);
      expect(tipo(await d.habitos.obtener('no-existe', fecha: hoy)), TipoError.noEncontrado);
    });
  });

  group('escalera', () {
    test('aceptar sube nivel y meta; responder otra vez da 409', () async {
      await entrar('demo@kaizen.test');
      final s = (await d.escalera.sugerencias()).valorONulo!.single;
      final r = (await d.escalera.responder(s.id, aceptar: true)).valorONulo!;
      expect(r.estado, EstadoSugerencia.aceptada);
      expect(r.nivel, 4);
      expect(r.metaNueva, 11);
      expect(tipo(await d.escalera.responder(s.id, aceptar: false)), TipoError.sugerenciaResuelta);
      final e = (await d.habitos.escalera(s.habitoId)).valorONulo!;
      expect(e.nivelActual, 4);
      expect(e.niveles.last.meta, 11);
      // Los dos cambios de nivel sembrados (7 → 8.5 → 10) y la subida que se acaba de aceptar.
      expect([for (final c in e.historial) (c.de, c.a, c.estado)], [
        (7.0, 8.5, EstadoSugerencia.aceptada),
        (8.5, 10.0, EstadoSugerencia.aceptada),
        (10.0, 11.0, EstadoSugerencia.aceptada),
      ]);
      expect(e.historial.last.motivo, MotivoSugerencia.cumplimientoAlto);
      expect(tipo(await d.escalera.responder('no-existe', aceptar: true)), TipoError.noEncontrado);
    });

    test('"Mantener" no cambia la meta', () async {
      await entrar('latam@kaizen.test');
      final s = (await d.escalera.sugerencias()).valorONulo!.single;
      final r = (await d.escalera.responder(s.id, aceptar: false)).valorONulo!;
      expect(r.estado, EstadoSugerencia.rechazada);
      expect(r.metaNueva, isNull);
      expect(datos.habitos[s.habitoId]!.meta, 15);
    });
  });

  group('cápsulas', () {
    test('la de 7 días de Tomar agua se abre; la de 66 responde "Racha X de 66"', () async {
      await entrar('demo@kaizen.test');
      final lista = (await d.capsulas.listar()).valorONulo!;
      final agua = lista.firstWhere((c) => c.habitoNombre == 'Tomar agua');
      final ejercicio = lista.firstWhere((c) => c.rachaObjetivo == 66);
      expect(agua.sePuedeAbrir, isTrue);
      expect(ejercicio.sePuedeAbrir, isFalse);
      final sellada = await d.capsulas.abrir(ejercicio.id);
      expect(tipo(sellada), TipoError.capsulaSellada);
      expect(sellada.errorONulo!.problema!.entero('racha'), 8);
      expect(sellada.errorONulo!.problema!.entero('objetivo'), 66);
      final abierta = (await d.capsulas.abrir(agua.id)).valorONulo!;
      expect(abierta.mensaje, contains('sí pudiste'));
      expect(
        (await d.capsulas.abrir(agua.id)).valorONulo!.mensaje,
        abierta.mensaje,
        reason: 'abrir otra vez devuelve el mensaje',
      );
      expect((await d.capsulas.listar(estado: EstadoCapsula.abierta)).valorONulo, hasLength(1));
      expect(tipo(await d.capsulas.abrir('no-existe')), TipoError.noEncontrado);
    });

    test('crear: 4096 bytes y objetivo 7/30/66; nunca guarda la foto, solo tiene_foto', () async {
      await entrar('demo@kaizen.test');
      final h = datos.habitos.values.firstWhere((x) => x.usuarioId == 'u-demo');
      final c = await d.capsulas.crear(
        NuevaCapsula(habitoId: h.id, mensaje: 'Hola', rachaObjetivo: 7, tieneFoto: true),
      );
      expect(c.valorONulo!.tieneFoto, isTrue);
      expect(c.valorONulo!.progreso, 0);
      expect(
        tipo(
          await d.capsulas.crear(
            NuevaCapsula(habitoId: h.id, mensaje: '😀' * 1025, rachaObjetivo: 7, tieneFoto: false),
          ),
        ),
        TipoError.validacion,
      );
      expect(
        tipo(await d.capsulas.crear(NuevaCapsula(habitoId: h.id, mensaje: 'x', rachaObjetivo: 21, tieneFoto: false))),
        TipoError.validacion,
      );
      expect(
        (await d.capsulas.crear(
          NuevaCapsula(habitoId: h.id, mensaje: 'x', rachaObjetivo: 30, tieneFoto: false),
          rutaFoto: 'capsulas/no-viaja.jpg',
        )).valorONulo!.rachaObjetivo,
        30,
      );
      expect(await d.capsulas.foto(c.valorONulo!.id), isNull, reason: 'solo la capa local sabe la ruta');
    });
  });

  group('recomendaciones, días protegidos y fuentes (v1.7)', () {
    test('100 recomendaciones: 20 por categoría, de subcategorías del catálogo, con el id de la base', () async {
      await entrar('demo@kaizen.test');
      final recs = (await d.habitos.recomendados()).valorONulo!;
      expect(recs, hasLength(100));
      final porCategoria = <String, int>{};
      for (final r in recs) {
        porCategoria[r.categoria.clave] = (porCategoria[r.categoria.clave] ?? 0) + 1;
        expect(datos.categorias.subcategoria(r.subcategoria.id), isNotNull, reason: r.clave);
      }
      expect(porCategoria, {'ejercicio': 20, 'salud': 20, 'educacion': 20, 'bienestar': 20, 'finanzas': 20});
      final caminar = recs.firstWhere((r) => r.clave == 'caminar_rapido');
      expect(caminar.id, 'e34965d9-e9ee-9413-31db-81d7be7fef64', reason: "md5('kaizen-recomendacion:caminar_rapido')");
      expect(
        recs.map((r) => r.porque).where((p) => RegExp(r'\(?[A-Z][a-z]+ (et al\. )?(19|20)\d\d').hasMatch(p)),
        isEmpty,
        reason: 'el "por qué" no lleva cita',
      );
    });

    test('la zona de cada recomendación (de la base) coincide con EvaluadorEvidencia (de la app)', () async {
      await entrar('demo@kaizen.test');
      for (final r in (await d.habitos.recomendados()).valorONulo!) {
        final sub = datos.categorias.subcategoria(r.subcategoria.id)!;
        final e = EvaluadorEvidencia.evaluar(sub, r.unidad, r.meta, r.frecuencia);
        expect(e.zona, r.zona, reason: r.clave);
        if (r.optimoDesde != null) {
          expect((e.optimoDesde, e.optimoHasta), (r.optimoDesde, r.optimoHasta), reason: r.clave);
        }
      }
    });

    test('crear desde una recomendación: copia todo y solo cambia la prioridad', () async {
      await entrar('demo@kaizen.test');
      final r = (await d.habitos.recomendados()).valorONulo!.firstWhere((x) => x.clave == 'meditar_10');
      final h = (await d.habitos.crearRecomendado(r.id, prioridad: Prioridad.alta)).valorONulo!;
      expect(
        (h.nombre, h.meta, h.unidad, h.frecuencia, h.intencion, h.prioridad, h.recomendacionId),
        ('Meditar 10 minutos', 10.0, 'min', const Diaria(), 'Al despertar', Prioridad.alta, r.id),
      );
      expect(h.categoria.clave, 'bienestar');
      expect(h.evaluacion!.zona, ZonaEvidencia.optimo);
      expect((await d.habitos.listar(fecha: hoy)).valorONulo!.map((x) => x.id), contains(h.id));
      expect(tipo(await d.habitos.crearRecomendado(r.id, prioridad: 7)), TipoError.validacion);
      expect(tipo(await d.habitos.crearRecomendado('no-existe')), TipoError.recomendacionNoDisponible);
      datos.recomendadosInactivos.add(r.id);
      expect(tipo(await d.habitos.crearRecomendado(r.id)), TipoError.recomendacionNoDisponible);
      expect((await d.habitos.recomendados()).valorONulo!, hasLength(99), reason: 'las inactivas no se listan');
    });

    test('días protegidos: el sábado 21 de Leer; rango máximo de 366 días; solo hábitos propios', () async {
      await entrar('demo@kaizen.test');
      final leer = datos.habitosDe('u-demo').firstWhere((h) => h.nombre == 'Leer').id;
      final dias = (await d.habitos.diasProtegidos(leer, desde: DateTime.utc(2026, 11), hasta: hoy)).valorONulo!;
      expect(dias, contains(DateTime.utc(2026, 11, 21)));
      expect(dias.every((x) => !x.isBefore(DateTime.utc(2026, 11)) && !x.isAfter(hoy)), isTrue);
      expect(tipo(await d.habitos.diasProtegidos(leer, desde: DateTime.utc(2025), hasta: hoy)), TipoError.validacion);
      await entrar('latam@kaizen.test');
      expect(
        tipo(await d.habitos.diasProtegidos(leer, desde: DateTime.utc(2026, 11), hasta: hoy)),
        TipoError.noEncontrado,
      );
    });

    test('fuentes: las 58, y toda fuente citada por una recomendación existe', () async {
      await entrar('demo@kaizen.test');
      final fuentes = (await d.categorias.fuentes()).valorONulo!;
      expect(fuentes.map((f) => f.clave), [for (var i = 1; i <= 58; i++) 'F${i.toString().padLeft(2, '0')}']);
      final claves = fuentes.map((f) => f.clave).toSet();
      for (final r in datos.recomendados) {
        expect(claves.containsAll(r.fuentes.split(', ')), isTrue, reason: r.clave);
      }
    });
  });

  group('progreso, señales y laboratorio', () {
    test('progreso por semana, mes y año (semana de lunes a domingo)', () async {
      await entrar('demo@kaizen.test');
      final s = (await d.progreso.obtener(Periodo.semana, fecha: hoy)).valorONulo!;
      expect(s.desde, DateTime.utc(2026, 11, 23));
      expect(s.hasta, DateTime.utc(2026, 11, 29));
      expect(s.habitosActivos, 5);
      // Como la API (29-nov): todos los días de la semana; los que no llegan, con cumplimiento null.
      expect(s.porDia, hasLength(7));
      expect(s.porDia.first.programados, 5);
      expect(s.porDia.first.cumplidos, 2, reason: 'Tomar agua y Ejercicio, como en el bosquejo "2 de 5"');
      expect(s.porDia.first.cumplimiento, 40);
      expect(s.porDia.skip(1).map((x) => x.cumplimiento), everyElement(isNull));
      expect(s.cumplimiento, 40, reason: 'solo cuenta lo que ya pasó');
      expect(s.mejoresRachas.first.categoria, 'Educación', reason: 'Leer (34 días) es de Educación');
      expect(s.crecimientoMetas, greaterThan(0));
      final m = (await d.progreso.obtener(Periodo.mes, fecha: hoy)).valorONulo!;
      expect(m.porDia, hasLength(30));
      expect(m.porDia.where((x) => x.cumplimiento == null && x.fecha.isAfter(hoy)), hasLength(7));
      expect((await d.progreso.obtener(Periodo.anio, fecha: hoy)).valorONulo!.hasta, DateTime.utc(2026, 12, 31));
    });

    test(
      'actividad_semanal (v1.6): minutos aeróbicos de la semana; el vigoroso cuenta doble; sin aeróbicos, null',
      () async {
        await entrar('latam@kaizen.test');
        expect((await d.progreso.obtener(Periodo.semana, fecha: hoy)).valorONulo!.actividadSemanal, isNull);

        await entrar('demo@kaizen.test');
        final antes = (await d.progreso.obtener(Periodo.semana, fecha: hoy)).valorONulo!.actividadSemanal!;
        expect(antes.minutosVigorosos, 0);
        expect(antes.equivalenteModerado, antes.minutosModerados);
        expect(antes.semana, '2026-W48');

        final correr = (await d.habitos.crear(
          NuevoHabito(
            nombre: 'Correr',
            subcategoriaId: datos.subcategoriaPorClave('vigoroso').id,
            frecuencia: const Diaria(),
            meta: 20,
            unidad: 'min',
          ),
        )).valorONulo!;
        // Creado a las 18:00 (00:00 UTC del día siguiente): el check-in de hoy sí se acepta.
        final checkin = await d.registros.registrar(
          NuevoRegistro(
            id: 'v1',
            habitoId: correr.id,
            fecha: hoy,
            cumplido: true,
            valor: 25,
            origen: OrigenRegistro.rapido,
          ),
        );
        expect(checkin.esExito, isTrue, reason: '$checkin');
        // Antes de crearse no se puede registrar (y la semana pasada tampoco contaría).
        expect(
          tipo(
            await d.registros.registrar(
              NuevoRegistro(
                id: 'v0',
                habitoId: correr.id,
                fecha: hoy.subtract(const Duration(days: 7)),
                cumplido: true,
                origen: OrigenRegistro.manual,
              ),
            ),
          ),
          TipoError.fechaFueraDeRango,
        );
        final despues = (await d.progreso.obtener(Periodo.semana, fecha: hoy)).valorONulo!.actividadSemanal!;
        expect(despues.minutosVigorosos, 25);
        expect(despues.minutosModerados, antes.minutosModerados);
        expect(despues.equivalenteModerado, antes.minutosModerados + 50);
        expect(despues.cumplida, despues.equivalenteModerado >= 150);
        expect(despues.faltante, despues.cumplida ? 0 : 150 - despues.equivalenteModerado);
      },
    );

    test('señales exigen consentimiento (403) y se reemplazan el mismo día', () async {
      await entrar('nuevo@kaizen.test');
      expect(tipo(await d.senales.guardar(Senal(fecha: hoy, animo: 3, energia: 3))), TipoError.consentimientoRequerido);
      await entrar('demo@kaizen.test');
      await d.senales.guardar(Senal(fecha: hoy, animo: 3, energia: 3));
      await d.senales.guardar(Senal(fecha: hoy, animo: 5, energia: 4));
      final lista = (await d.senales.listar(desde: hoy, hasta: hoy)).valorONulo!;
      expect(lista.single.animo, 5);
      expect(tipo(await d.senales.guardar(Senal(fecha: hoy, animo: 6, energia: 4))), TipoError.validacion);
    });

    test('laboratorio: perspectivas, datos insuficientes y analítica caída (503)', () async {
      await entrar('demo@kaizen.test');
      final p = (await d.laboratorio.perspectivas()).valorONulo!;
      expect(p.datosSuficientes, isTrue);
      expect(p.perspectivas.first.categoria, 'Ejercicio');
      expect(p.perspectivas.first.habitos.single.nombre, 'Ejercicio');
      expect(p.semana, '2026-W47');
      datos.analiticaDisponible = false;
      expect(tipo(await d.laboratorio.perspectivas()), TipoError.analiticaNoDisponible);
      datos.analiticaDisponible = true;
      await entrar('nuevo@kaizen.test');
      final n = (await d.laboratorio.perspectivas(semana: '2026-W46')).valorONulo!;
      expect(n.datosSuficientes, isFalse);
      expect(n.perspectivas, isEmpty);
    });

    test('laboratorio (Paso 13): datos suficientes según la semana, perspectivas de los hábitos propios', () async {
      await entrar('demo@kaizen.test');
      // Señales del 24-oct al 22-nov (30 días antes del lunes 23): la W44 (26-oct al 1-nov) llega a 9 días.
      expect((await d.laboratorio.perspectivas(semana: '2026-W44')).valorONulo!.datosSuficientes, isFalse);
      expect((await d.laboratorio.perspectivas(semana: '2026-W45')).valorONulo!.datosSuficientes, isTrue);
      final p = (await d.laboratorio.perspectivas()).valorONulo!;
      expect(p.perspectivas, hasLength(7));
      expect(p.perspectivas.map((x) => x.categoria).toSet(), {'Ejercicio', 'Salud', 'Educación'});
      final formado = p.perspectivas.firstWhere((x) => x.tipo == TipoPerspectiva.habitoFormado);
      expect((formado.dias, formado.habitos.single.nombre), (66, 'Tomar agua'));
      expect(tipo(await d.laboratorio.perspectivas(semana: '2026-47')), TipoError.validacion);
      expect(await LaboratorioRepositoryFake(datos).guardadas(), isNull, reason: 'el fake solo no guarda copia');

      await entrar('latam@kaizen.test');
      final l = (await d.laboratorio.perspectivas()).valorONulo!;
      expect(l.perspectivas.map((x) => x.tipo), [TipoPerspectiva.franjaHoraria, TipoPerspectiva.habitoFormado]);
    });
  });

  group('cuenta (ARCO)', () {
    test('ver, cambiar nombre y contraseña', () async {
      await entrar('demo@kaizen.test');
      expect((await d.cuenta.obtener()).valorONulo!.email, 'demo@kaizen.test');
      expect((await d.cuenta.cambiarNombre('Dani')).valorONulo!.nombre, 'Dani');
      expect(tipo(await d.cuenta.cambiarNombre('')), TipoError.validacion);
      expect(
        tipo(await d.cuenta.cambiarContrasena(actual: 'mala', nueva: 'una-contrasena-nueva-larga')),
        TipoError.credencialesInvalidas,
      );
      expect(
        tipo(await d.cuenta.cambiarContrasena(actual: DatosDemo.contrasenaDemo, nueva: 'corta')),
        TipoError.validacion,
      );
      expect(
        (await d.cuenta.cambiarContrasena(
          actual: DatosDemo.contrasenaDemo,
          nueva: 'una-contrasena-nueva-larga',
        )).esExito,
        isTrue,
      );
    });

    test('retirar el consentimiento borra las señales; exportar no incluye mensajes sellados', () async {
      await entrar('demo@kaizen.test');
      final r = (await d.cuenta.cambiarConsentimiento(senales: false)).valorONulo!;
      expect(r.senalesBorradas, 30);
      expect((await d.cuenta.cambiarConsentimiento(senales: true)).valorONulo!.senales, isTrue);
      final datosExportados = (await d.cuenta.exportarDatos()).valorONulo!;
      expect(
        datosExportados.keys,
        containsAll(['cuenta', 'habitos', 'registros', 'niveles', 'sugerencias', 'senales', 'capsulas']),
      );
      expect((datosExportados['capsulas'] as List).every((c) => !(c as Map).containsKey('mensaje')), isTrue);
    });

    test('eliminar la cuenta exige la contraseña y borra todo', () async {
      await entrar('latam@kaizen.test');
      expect(tipo(await d.cuenta.eliminar(contrasena: 'mala')), TipoError.credencialesInvalidas);
      expect((await d.cuenta.eliminar(contrasena: DatosDemo.contrasenaDemo)).esExito, isTrue);
      expect(datos.usuarios.containsKey('u-latam'), isFalse);
      expect(datos.habitos.values.any((h) => h.usuarioId == 'u-latam'), isFalse);
      expect(
        tipo(await d.auth.entrar(email: 'latam@kaizen.test', contrasena: DatosDemo.contrasenaDemo)),
        TipoError.credencialesInvalidas,
      );
    });
  });

  group('admin', () {
    test('un usuario normal recibe 403', () async {
      await entrar('demo@kaizen.test');
      expect(tipo(await d.admin.metricas()), TipoError.rolInsuficiente);
      expect(tipo(await d.admin.usuarios(const FiltroUsuarios())), TipoError.rolInsuficiente);
    });

    test('usuarios enmascarados, paginados, con filtros y búsqueda exacta', () async {
      await entrar('admin@kaizen.test');
      final p1 = (await d.admin.usuarios(const FiltroUsuarios())).valorONulo!;
      expect(p1.total, 50);
      expect(p1.elementos, hasLength(20));
      expect(p1.paginas, 3);
      expect(p1.elementos.every((u) => u.emailMascara.contains('***')), isTrue);
      final latam = (await d.admin.usuarios(const FiltroUsuarios(region: 'LATAM'))).valorONulo!;
      expect(latam.elementos.every((u) => u.region == 'LATAM'), isTrue);
      expect((await d.admin.usuarios(const FiltroUsuarios(email: 'DEMO@kaizen.test'))).valorONulo!.total, 1);
      expect(
        (await d.admin.usuarios(const FiltroUsuarios(email: 'demo'))).valorONulo!.total,
        0,
        reason: 'sin búsqueda parcial',
      );
      expect((await d.admin.usuarios(const FiltroUsuarios(suspendido: true))).valorONulo!.total, 1);
      expect(AdminRepositoryFake.enmascararNombre('Daniela Demo'), 'D****** D***');
      expect(AdminRepositoryFake.enmascararCorreo('demo@kaizen.test'), 'd***@kaizen.test');
    });

    test('suspender: motivo 3–200, nunca a un admin; reactivar', () async {
      await entrar('admin@kaizen.test');
      expect(tipo(await d.admin.cambiarSuspension('u-demo', suspendido: true, motivo: 'no')), TipoError.validacion);
      expect(
        tipo(await d.admin.cambiarSuspension('u-admin', suspendido: true, motivo: 'Prueba')),
        TipoError.rolInsuficiente,
      );
      expect(
        tipo(await d.admin.cambiarSuspension('nadie', suspendido: true, motivo: 'Prueba')),
        TipoError.noEncontrado,
      );
      final s = (await d.admin.cambiarSuspension('u-demo', suspendido: true, motivo: 'Publica spam')).valorONulo!;
      expect(s.suspendido, isTrue);
      expect(s.suspensionMotivo, 'Publica spam');
      expect((await d.admin.cambiarSuspension('u-demo', suspendido: false)).valorONulo!.suspendido, isFalse);
    });

    test('categorías: crear, duplicado sin importar mayúsculas, desactivar', () async {
      await entrar('admin@kaizen.test');
      expect((await d.admin.categorias()).valorONulo, hasLength(5));
      final m = (await d.admin.crearCategoria('Música')).valorONulo!;
      expect(tipo(await d.admin.crearCategoria('música')), TipoError.nombreDuplicado);
      expect(tipo(await d.admin.crearCategoria('M')), TipoError.validacion);
      expect((await d.admin.actualizarCategoria(m.id, activa: false)).valorONulo!.activa, isFalse);
      expect(tipo(await d.admin.actualizarCategoria(m.id, nombre: 'Salud')), TipoError.nombreDuplicado);
      expect(tipo(await d.admin.actualizarCategoria('no', activa: true)), TipoError.noEncontrado);
      await entrar('demo@kaizen.test');
      expect(
        (await d.categorias.listar()).valorONulo!.any((c) => c.nombre == 'Música'),
        isFalse,
        reason: 'solo activas',
      );
    });

    test('métricas, analítica I1–I8 con su forma y clúster; 503 de cada uno', () async {
      await entrar('admin@kaizen.test');
      expect((await d.admin.metricas()).valorONulo!.resumen.categoriasActivas, 5);
      final a = (await d.admin.analitica()).valorONulo!;
      expect(a.datosSinteticos, isTrue);
      expect([for (final i in a.indicadores) i.codigo], ['I1', 'I2', 'I3', 'I4', 'I5', 'I6', 'I7', 'I8']);
      expect(
        [for (final i in a.indicadores) i.grafica],
        [
          'lineas',
          'boxplot',
          'barras',
          'barras_agrupadas',
          'mapa_calor',
          'barras_agrupadas',
          'barras_apiladas',
          'barras',
        ],
      );
      expect(a.indicador('I1')!.series, hasLength(90));
      expect(a.indicador('I2')!.series.first.keys, containsAll(['min', 'q1', 'mediana', 'q3', 'max', 'n']));
      expect(
        a.indicador('I7')!.series.first.keys,
        containsAll(['bajo', 'optimo', 'alto', 'excesivo', 'sin_referencia']),
      );
      expect(a.resumen.porRegion, hasLength(3));
      expect((await d.admin.cluster()).valorONulo!.enLinea, 3);

      datos.analiticaDisponible = false;
      expect(tipo(await d.admin.analitica()), TipoError.analiticaNoDisponible);
      datos.clusterDisponible = false;
      expect(tipo(await d.admin.cluster()), TipoError.servicioNoDisponible);
    });

    test('subcategorías: desactivar y volver a activar', () async {
      await entrar('admin@kaizen.test');
      final pasos = (await d.admin.categorias()).valorONulo!
          .expand((c) => c.subcategorias)
          .firstWhere((s) => s.clave == 'pasos');
      expect((await d.admin.actualizarSubcategoria(pasos.id, activa: false)).valorONulo!.activa, isFalse);
      expect(
        (await d.admin.categorias()).valorONulo!
            .expand((c) => c.subcategorias)
            .firstWhere((s) => s.id == pasos.id)
            .activa,
        isFalse,
      );
      expect((await d.admin.actualizarSubcategoria(pasos.id, activa: true)).valorONulo!.activa, isTrue);
      expect(tipo(await d.admin.actualizarSubcategoria('no-existe', activa: true)), TipoError.noEncontrado);
    });
  });

  test('fallarSiguiente simula un error una sola vez; la latencia se respeta', () async {
    await entrar('demo@kaizen.test');
    datos.fallarSiguiente(const ErrorApp(TipoError.primarioNoDisponible));
    expect(tipo(await d.categorias.listar()), TipoError.primarioNoDisponible);
    expect((await d.categorias.listar()).esExito, isTrue);
    datos.latencia = const Duration(milliseconds: 30);
    final reloj = Stopwatch()..start();
    await d.categorias.listar();
    expect(reloj.elapsedMilliseconds, greaterThanOrEqualTo(25));
    expect(datos.totalRegistros, greaterThan(300));
  });
}
