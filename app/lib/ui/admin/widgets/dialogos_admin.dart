import 'package:flutter/material.dart';

import '../../../data/services/api/errores_api.dart';
import '../../../domain/models/categoria.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../utils/command.dart';
import '../../../utils/validadores.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/campo_validado.dart';
import '../../core/widgets/mensaje_error.dart';

/// Botones de un diálogo: Cancelar y la acción (roja si [peligroso]).
List<Widget> _acciones(
  BuildContext context, {
  required bool ocupado,
  required String texto,
  required VoidCallback? onConfirmar,
  bool peligroso = false,
  Key? clave,
}) => [
  OutlinedButton(
    onPressed: ocupado ? null : () => Navigator.of(context).pop(false),
    style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44)),
    child: Text(AppLocalizations.of(context).cancelar),
  ),
  FilledButton(
    key: clave,
    onPressed: ocupado ? null : onConfirmar,
    style: FilledButton.styleFrom(
      minimumSize: const Size(96, 44),
      backgroundColor: peligroso ? KaizenColores.error : null,
    ),
    child: Text(texto),
  ),
];

/// "Suspender a j***@correo.com" (`PATCH /admin/usuarios/{id}`): pide el motivo (3–200, queda en la bitácora).
/// Devuelve `true` si se suspendió.
class DialogoSuspender extends StatefulWidget {
  const DialogoSuspender({required this.comando, required this.id, required this.correo, super.key});

  final Command1<Object?, ({String id, String motivo})> comando;
  final String id;
  final String correo;

  static Future<bool> mostrar(
    BuildContext context, {
    required Command1<Object?, ({String id, String motivo})> comando,
    required String id,
    required String correo,
  }) async {
    comando.limpiar();
    return await showDialog<bool>(
          context: context,
          builder: (_) => DialogoSuspender(comando: comando, id: id, correo: correo),
        ) ??
        false;
  }

  @override
  State<DialogoSuspender> createState() => _DialogoSuspenderState();
}

class _DialogoSuspenderState extends State<DialogoSuspender> {
  final _form = GlobalKey<FormState>();
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _suspender() async {
    if (!(_form.currentState?.validate() ?? false)) {
      return;
    }
    await widget.comando.ejecutar((id: widget.id, motivo: _motivo.text.trim()));
    if (mounted && widget.comando.completado) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.comando,
      builder: (context, _) {
        final error = widget.comando.error;
        final errorMotivo = error?.tipo == TipoError.validacion ? error!.errorDe('motivo') : null;
        final general = switch (error) {
          null => null,
          _ when errorMotivo != null => null,
          final e when e.tipo == TipoError.rolInsuficiente => t.adminNoSeSuspendeAdmin,
          final e => mensajeDeError(e, t),
        };
        return AlertDialog(
          key: const ValueKey('dialogo-suspender'),
          title: Text(t.adminSuspenderTitulo(widget.correo)),
          content: SizedBox(
            width: 440,
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t.adminSuspenderTexto),
                  const SizedBox(height: KaizenMedidas.e16),
                  CampoValidado(
                    key: const ValueKey('campo-motivo'),
                    etiqueta: t.adminMotivo,
                    controller: _motivo,
                    ayuda: t.adminMotivoAyuda,
                    maxLineas: 3,
                    validador: validadorDe(Validadores.motivoSuspension, t),
                    errorServidor: errorMotivo,
                    onCambio: (_) => widget.comando.limpiar(),
                  ),
                  if (general != null) ...[const SizedBox(height: KaizenMedidas.e12), MensajeError(general)],
                ],
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          actions: _acciones(
            context,
            ocupado: widget.comando.ejecutando,
            texto: t.adminSuspender,
            onConfirmar: _suspender,
            peligroso: true,
            clave: const ValueKey('boton-confirmar-suspender'),
          ),
        );
      },
    );
  }
}

/// Crear una categoría (`POST /admin/categorias`) o editar una existente (`PATCH`): nombre, activa y la lista de sus
/// subcategorías con su interruptor (`PATCH /admin/subcategorias/{id}`). Devuelve `true` si guardó algo.
class DialogoCategoria extends StatefulWidget {
  const DialogoCategoria({
    required this.crear,
    required this.actualizar,
    required this.actualizarSub,
    this.categoria,
    super.key,
  });

  /// `null` = categoría nueva.
  final Categoria? categoria;
  final Command1<Categoria, String> crear;
  final Command1<Categoria, ({String id, String? nombre, bool? activa})> actualizar;
  final Command1<Subcategoria, ({String id, bool activa})> actualizarSub;

  static Future<bool> mostrar(
    BuildContext context, {
    required Command1<Categoria, String> crear,
    required Command1<Categoria, ({String id, String? nombre, bool? activa})> actualizar,
    required Command1<Subcategoria, ({String id, bool activa})> actualizarSub,
    Categoria? categoria,
  }) async {
    crear.limpiar();
    actualizar.limpiar();
    actualizarSub.limpiar();
    return await showDialog<bool>(
          context: context,
          builder: (_) => DialogoCategoria(
            categoria: categoria,
            crear: crear,
            actualizar: actualizar,
            actualizarSub: actualizarSub,
          ),
        ) ??
        false;
  }

  @override
  State<DialogoCategoria> createState() => _DialogoCategoriaState();
}

class _DialogoCategoriaState extends State<DialogoCategoria> {
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.categoria?.nombre ?? '');
  late bool _activa = widget.categoria?.activa ?? true;
  late final Map<String, bool> _subs = {
    for (final s in widget.categoria?.subcategorias ?? const <Subcategoria>[]) s.id: s.activa,
  };
  bool _cambioSub = false;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Command<Categoria> get _comando => widget.categoria == null ? widget.crear : widget.actualizar;

  Future<void> _guardar() async {
    if (!(_form.currentState?.validate() ?? false)) {
      return;
    }
    final c = widget.categoria;
    if (c == null) {
      await widget.crear.ejecutar(_nombre.text.trim());
    } else {
      final nombre = _nombre.text.trim() == c.nombre ? null : _nombre.text.trim();
      final activa = _activa == c.activa ? null : _activa;
      if (nombre == null && activa == null) {
        if (mounted) {
          Navigator.of(context).pop(_cambioSub);
        }
        return;
      }
      await widget.actualizar.ejecutar((id: c.id, nombre: nombre, activa: activa));
    }
    if (mounted && _comando.completado) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _cambiarSub(Subcategoria s, bool activa) async {
    await widget.actualizarSub.ejecutar((id: s.id, activa: activa));
    if (mounted && widget.actualizarSub.completado) {
      setState(() {
        _subs[s.id] = activa;
        _cambioSub = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final c = widget.categoria;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.crear, widget.actualizar, widget.actualizarSub]),
      builder: (context, _) {
        final error = _comando.error ?? widget.actualizarSub.error;
        final errorNombre = switch (error) {
          final e? when e.tipo == TipoError.validacion => e.errorDe('nombre'),
          final e? when e.tipo == TipoError.nombreDuplicado => t.errorNombreDuplicado,
          _ => null,
        };
        final general = error == null || errorNombre != null ? null : mensajeDeError(error, t);
        final ocupado = _comando.ejecutando || widget.actualizarSub.ejecutando;
        return AlertDialog(
          key: const ValueKey('dialogo-categoria'),
          title: Text(c == null ? t.adminNuevaCategoria : t.adminEditarCategoria(c.nombre)),
          content: SizedBox(
            width: 460,
            child: Form(
              key: _form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CampoValidado(
                      key: const ValueKey('campo-nombre-categoria'),
                      etiqueta: t.adminNombreCategoria,
                      controller: _nombre,
                      ayuda: t.adminNombreCategoriaAyuda,
                      validador: validadorDe(Validadores.nombreCategoria, t),
                      errorServidor: errorNombre,
                      onCambio: (_) => _comando.limpiar(),
                    ),
                    if (c != null) ...[
                      SwitchListTile(
                        key: const ValueKey('interruptor-categoria'),
                        contentPadding: EdgeInsets.zero,
                        value: _activa,
                        onChanged: ocupado ? null : (v) => setState(() => _activa = v),
                        title: Text(t.adminCategoriaActiva),
                        subtitle: Text(t.adminCategoriaActivaAyuda),
                      ),
                      const Divider(),
                      Text(t.adminSubcategorias, style: Theme.of(context).textTheme.titleSmall),
                      if (c.subcategorias.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: KaizenMedidas.e8),
                          child: Text(t.adminSinSubcategorias),
                        ),
                      for (final s in c.subcategorias)
                        SwitchListTile(
                          key: ValueKey('interruptor-sub-${s.clave.isEmpty ? s.id : s.clave}'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: _subs[s.id] ?? s.activa,
                          onChanged: ocupado ? null : (v) => _cambiarSub(s, v),
                          title: Text(s.nombre),
                        ),
                    ],
                    if (general != null) ...[const SizedBox(height: KaizenMedidas.e12), MensajeError(general)],
                  ],
                ),
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          actions: _acciones(
            context,
            ocupado: ocupado,
            texto: c == null ? t.adminCrear : t.adminGuardar,
            onConfirmar: _guardar,
            clave: const ValueKey('boton-guardar-categoria'),
          ),
        );
      },
    );
  }
}
