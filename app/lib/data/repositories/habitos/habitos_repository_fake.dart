import '../../../domain/models/categoria.dart';
import '../../../domain/models/escalera.dart';
import '../../../domain/models/frecuencia.dart';
import '../../../domain/models/habito.dart';
import '../../../domain/models/recomendacion.dart';
import '../../../domain/models/registro.dart';
import '../../../utils/result.dart';
import '../../../utils/validadores.dart';
import '../../fake/datos_demo.dart';
import '../../services/api/errores_api.dart';
import 'habitos_repository.dart';

class HabitosRepositoryFake implements HabitosRepository {
  HabitosRepositoryFake(this._datos);

  final DatosDemo _datos;

  void _validarFecha(DateTime fecha) {
    if (fecha.difference(_datos.hoy).inDays.abs() > 1) {
      throw DatosDemo.error(TipoError.fechaFueraDeRango, 422, 'Fecha no válida');
    }
  }

  @override
  Future<Result<List<Habito>>> listar({required DateTime fecha, bool archivados = false}) => _datos.ejecutar(() {
    _validarFecha(fecha);
    final u = _datos.usuarioDeSesion();
    // Como la API (v1.6): por prioridad y después por nombre.
    return [
      for (final h in _datos.habitosDe(u.id))
        if (h.activo || archivados) _datos.aHabito(h, fecha),
    ]..sort(_orden);
  });

  static int _orden(Habito a, Habito b) {
    final p = a.prioridad.compareTo(b.prioridad);
    return p != 0 ? p : a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
  }

  /// La subcategoría debe existir y estar activa (KZ017); la unidad, ser una de las suyas (KZ016).
  Subcategoria _subcategoriaActiva(String id) {
    final sub = _datos.categorias.subcategoria(id);
    if (sub == null || !sub.activa) {
      throw DatosDemo.error(TipoError.subcategoriaInactiva, 422, 'La subcategoría no está disponible');
    }
    return sub;
  }

  static UnidadPermitida _unidadPermitida(Subcategoria sub, String unidad) {
    final u = sub.unidad(unidad.trim());
    if (u == null) {
      throw DatosDemo.error(TipoError.unidadNoPermitida, 422, 'La unidad no está permitida para esta subcategoría');
    }
    return u;
  }

  @override
  Future<Result<Habito>> obtener(String id, {required DateTime fecha}) => _datos.ejecutar(() {
    _validarFecha(fecha);
    return _datos.aHabito(_datos.habitoPropio(id), fecha);
  });

  @override
  Future<Result<Habito>> crear(NuevoHabito n) => _datos.ejecutar(() {
    final u = _datos.usuarioDeSesion();
    final campos = <String, String>{};
    if (Validadores.nombreHabito(n.nombre) != null) campos['nombre'] = '1 a 60 caracteres';
    if (Validadores.unidad(n.unidad) != null) campos['unidad'] = '1 a 20 caracteres';
    if (Validadores.meta('${n.meta}') != null) campos['meta'] = 'Mayor que 0, con hasta 2 decimales';
    if (Validadores.intencion(n.intencion) != null) campos['intencion'] = '1 a 120 caracteres';
    if (!Prioridad.todas.contains(n.prioridad)) campos['prioridad'] = '1, 2 o 3';
    if (campos.isNotEmpty) {
      throw DatosDemo.validacion(campos);
    }
    final sub = _subcategoriaActiva(n.subcategoriaId);
    final unidad = _unidadPermitida(sub, n.unidad);
    if (n.meta < unidad.minimo || n.meta > unidad.maximo) {
      throw DatosDemo.validacion({'meta': 'Entre ${unidad.minimo} y ${unidad.maximo} ${unidad.unidad}'});
    }
    final h = HabitoDemo(
      id: _datos.nuevoId(),
      usuarioId: u.id,
      nombre: n.nombre.trim(),
      unidad: n.unidad.trim(),
      meta: n.meta,
      nivel: 1,
      subcategoriaId: sub.id,
      categoriaId: _datos.categorias.categoriaDe(sub.id)!.id,
      prioridad: n.prioridad,
      intencion: n.intencion?.trim(),
      frecuencia: n.frecuencia,
      escaleraActiva: n.escaleraActiva,
      activo: true,
      fechaCreacion: _datos.ahora,
    );
    _datos.habitos[h.id] = h;
    _datos.niveles[h.id] = [Nivel(nivel: 1, meta: n.meta, desde: _datos.hoy)];
    return _datos.aHabito(h, _datos.hoy);
  });

  @override
  Future<Result<Habito>> actualizar(String id, CambiosHabito c) => _datos.ejecutar(() {
    final h = _datos.habitoPropio(id);
    // v1.9 (KZ019): un recomendado conserva su subcategoría y su unidad.
    final otraSubcategoria = c.subcategoriaId != null && c.subcategoriaId != h.subcategoriaId;
    final otraUnidad = c.unidad != null && c.unidad!.trim() != h.unidad;
    if (h.recomendacionId != null && (otraSubcategoria || otraUnidad)) {
      throw DatosDemo.error(
        TipoError.habitoRecomendado,
        409,
        'Un hábito recomendado conserva su categoría, subcategoría y unidad',
      );
    }
    // Meta (v1.9, como sp_cambiar_meta): en el rango de la unidad que quede (KZ011 → 422).
    if (c.meta != null) {
      final sub = _datos.subcategoria(c.subcategoriaId ?? h.subcategoriaId);
      final u = sub.unidad((c.unidad ?? h.unidad).trim());
      if (Validadores.meta('${c.meta}') != null || (u != null && (c.meta! < u.minimo || c.meta! > u.maximo))) {
        throw DatosDemo.validacion({
          'meta': u == null ? 'Meta no válida' : 'Entre ${u.minimo} y ${u.maximo} ${u.unidad}',
        });
      }
    }
    if (c.frecuencia case DiasSemana(:final mascara) when Validadores.mascaraDias(mascara) != null) {
      throw DatosDemo.validacion({'frecuencia': 'Elige al menos un día'});
    }
    if (c.subcategoriaId != null || c.unidad != null) {
      final sub = c.subcategoriaId == null
          ? _datos.subcategoria(h.subcategoriaId)
          : _subcategoriaActiva(c.subcategoriaId!);
      _unidadPermitida(sub, c.unidad ?? h.unidad);
      h
        ..subcategoriaId = sub.id
        ..categoriaId = _datos.categorias.categoriaDe(sub.id)!.id;
    }
    if (c.prioridad != null) {
      if (!Prioridad.todas.contains(c.prioridad)) {
        throw DatosDemo.validacion({'prioridad': '1, 2 o 3'});
      }
      h.prioridad = c.prioridad!;
    }
    if (c.intencion != null || c.quitarIntencion) {
      if (Validadores.intencion(c.intencion) != null) {
        throw DatosDemo.validacion({'intencion': '1 a 120 caracteres'});
      }
      h.intencion = c.intencion?.trim();
    }
    if (c.nombre != null) {
      if (Validadores.nombreHabito(c.nombre) != null) {
        throw DatosDemo.validacion({'nombre': '1 a 60 caracteres'});
      }
      h.nombre = c.nombre!.trim();
    }
    if (c.unidad != null) {
      h.unidad = c.unidad!.trim();
    }
    if (c.meta != null && c.meta != h.meta) {
      // Abre un nivel nuevo desde hoy (o corrige el que empezó hoy).
      final niveles = _datos.niveles.putIfAbsent(h.id, () => []);
      final ultimo = niveles.isEmpty ? null : niveles.removeLast();
      if (ultimo != null && ultimo.desde == _datos.hoy) {
        niveles.add(Nivel(nivel: ultimo.nivel, meta: c.meta!, desde: ultimo.desde));
      } else {
        if (ultimo != null) {
          niveles.add(Nivel(nivel: ultimo.nivel, meta: ultimo.meta, desde: ultimo.desde, hasta: _datos.hoy));
        }
        h.nivel = (ultimo?.nivel ?? 0) + 1;
        niveles.add(Nivel(nivel: h.nivel, meta: c.meta!, desde: _datos.hoy));
      }
      h.meta = c.meta!;
    }
    if (c.frecuencia != null) {
      h.frecuencia = c.frecuencia!;
    }
    final cambioMetaOFrecuencia = c.meta != null || c.frecuencia != null;
    final apagaEscalera = c.escaleraActiva == false || c.activo == false || cambioMetaOFrecuencia;
    if (c.escaleraActiva != null) {
      h.escaleraActiva = c.escaleraActiva!;
    }
    if (c.activo != null) {
      h.activo = c.activo!;
    }
    if (apagaEscalera) {
      // Igual que la base: la sugerencia pendiente expira.
      for (final s in _datos.sugerencias.values.toList()) {
        if (s.habitoId == h.id && s.estado == EstadoSugerencia.pendiente) {
          _datos.sugerencias[s.id] = Sugerencia(
            id: s.id,
            habitoId: s.habitoId,
            habitoNombre: s.habitoNombre,
            tipo: s.tipo,
            metaActual: s.metaActual,
            metaPropuesta: s.metaPropuesta,
            cumplimiento14d: s.cumplimiento14d,
            motivo: s.motivo,
            cita: s.cita,
            estado: EstadoSugerencia.expirada,
            creadaEn: s.creadaEn,
            resueltaEn: _datos.ahora,
          );
        }
      }
    }
    return _datos.aHabito(h, _datos.hoy);
  });

  /// Como `sp_eliminar_habito` (v1.9): borra el hábito y en cascada sus check-ins, niveles, sugerencias y cápsulas.
  /// Los logros ganados se quedan.
  @override
  Future<Result<void>> eliminar(String id) => _datos.ejecutar(() {
    final h = _datos.habitoPropio(id);
    _datos.habitos.remove(h.id);
    _datos.registros.remove(h.id);
    _datos.niveles.remove(h.id);
    _datos.sugerencias.removeWhere((_, s) => s.habitoId == h.id);
    _datos.capsulas.removeWhere((_, c) => c.habitoId == h.id);
  });

  @override
  Future<Result<List<Registro>>> registros(String id, {required DateTime desde, required DateTime hasta}) =>
      _datos.ejecutar(() {
        if (Validadores.rangoFechas(desde, hasta) != null) {
          throw DatosDemo.validacion({'desde': 'Rango de máximo 366 días'});
        }
        final h = _datos.habitoPropio(id);
        final lista = [
          for (final r in (_datos.registros[h.id] ?? const <DateTime, Registro>{}).values)
            if (!r.fecha.isBefore(desde) && !r.fecha.isAfter(hasta)) r,
        ]..sort((a, b) => a.fecha.compareTo(b.fecha));
        return lista;
      });

  @override
  Future<Result<EscaleraHabito>> escalera(String id) => _datos.ejecutar(() {
    final h = _datos.habitoPropio(id);
    final pendiente = _datos.sugerencias.values
        .where((s) => s.habitoId == h.id && s.estado == EstadoSugerencia.pendiente)
        .firstOrNull;
    return EscaleraHabito(
      habitoId: h.id,
      escaleraActiva: h.escaleraActiva,
      nivelActual: h.nivel,
      metaActual: h.meta,
      unidad: h.unidad,
      niveles: List.of(_datos.niveles[h.id] ?? const []),
      sugerenciaPendiente: pendiente == null
          ? null
          : SugerenciaPendiente(
              id: pendiente.id,
              tipo: pendiente.tipo,
              metaPropuesta: pendiente.metaPropuesta,
              cumplimiento14d: pendiente.cumplimiento14d,
              motivo: pendiente.motivo,
            ),
      historial: [
        // Los niveles sembrados de la demo: cada cambio de nivel fue una subida aceptada.
        for (final (i, n) in (_datos.niveles[h.id] ?? const <Nivel>[]).indexed.skip(1))
          if (!_datos.sugerencias.values.any(
            (s) => s.habitoId == h.id && s.estado == EstadoSugerencia.aceptada && s.metaPropuesta == n.meta,
          ))
            CambioEscalera(
              fecha: n.desde,
              tipo: n.meta >= _datos.niveles[h.id]![i - 1].meta ? TipoSugerencia.subir : TipoSugerencia.bajar,
              de: _datos.niveles[h.id]![i - 1].meta,
              a: n.meta,
              estado: EstadoSugerencia.aceptada,
              motivo: n.meta >= _datos.niveles[h.id]![i - 1].meta
                  ? MotivoSugerencia.cumplimientoAlto
                  : MotivoSugerencia.cumplimientoBajo,
            ),
        for (final s in _datos.sugerencias.values)
          if (s.habitoId == h.id && s.estado != EstadoSugerencia.pendiente)
            CambioEscalera(
              fecha: s.resueltaEn ?? s.creadaEn,
              tipo: s.tipo,
              de: s.metaActual,
              a: s.metaPropuesta,
              estado: s.estado,
              motivo: s.motivo,
            ),
      ],
    );
  });

  /// Como `GET /habitos/recomendados`: las activas de subcategorías activas, en el orden del catálogo.
  @override
  Future<Result<List<HabitoRecomendado>>> recomendados() => _datos.ejecutar(() {
    _datos.usuarioDeSesion();
    return [
      for (final r in _datos.recomendados)
        if (!_datos.recomendadosInactivos.contains(r.id) &&
            (_datos.categorias.subcategoria(r.subcategoria.id)?.activa ?? false))
          r,
    ];
  });

  /// Como el trigger `trg_habito_0_recomendacion`: copia nombre, subcategoría, unidad, meta, frecuencia e intención;
  /// solo la prioridad la elige el usuario. KZ018 si la recomendación no está disponible.
  @override
  Future<Result<Habito>> crearRecomendado(String recomendacionId, {int prioridad = Prioridad.media}) =>
      _datos.ejecutar(() {
        final u = _datos.usuarioDeSesion();
        if (!Prioridad.todas.contains(prioridad)) {
          throw DatosDemo.validacion({'prioridad': '1, 2 o 3'});
        }
        final r = _datos.recomendados.where((x) => x.id == recomendacionId).firstOrNull;
        final sub = r == null ? null : _datos.categorias.subcategoria(r.subcategoria.id);
        if (r == null || sub == null || !sub.activa || _datos.recomendadosInactivos.contains(r.id)) {
          throw DatosDemo.error(TipoError.recomendacionNoDisponible, 422, 'La recomendación no está disponible');
        }
        final h = HabitoDemo(
          id: _datos.nuevoId(),
          usuarioId: u.id,
          nombre: r.nombre,
          unidad: r.unidad,
          meta: r.meta,
          nivel: 1,
          subcategoriaId: sub.id,
          categoriaId: _datos.categorias.categoriaDe(sub.id)!.id,
          prioridad: prioridad,
          intencion: r.momento,
          recomendacionId: r.id,
          frecuencia: r.frecuencia,
          escaleraActiva: true,
          activo: true,
          fechaCreacion: _datos.ahora,
        );
        _datos.habitos[h.id] = h;
        _datos.niveles[h.id] = [Nivel(nivel: 1, meta: r.meta, desde: _datos.hoy)];
        return _datos.aHabito(h, _datos.hoy);
      });

  @override
  Future<Result<Set<DateTime>>> diasProtegidos(String id, {required DateTime desde, required DateTime hasta}) =>
      _datos.ejecutar(() {
        if (Validadores.rangoFechas(desde, hasta) != null) {
          throw DatosDemo.validacion({'desde': 'Rango de máximo 366 días'});
        }
        final h = _datos.habitoPropio(id);
        return {
          for (final d in _datos.diasProtegidos(h))
            if (!d.isBefore(desde) && !d.isAfter(hasta)) d,
        };
      });
}
