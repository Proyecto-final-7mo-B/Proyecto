import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/capsulas/capsulas_repository.dart';
import '../../../data/repositories/habitos/habitos_repository.dart';
import '../../../data/services/fotos/servicio_fotos.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/rutas.dart';
import '../../../utils/reloj.dart';
import '../../../utils/result.dart';
import '../../core/mensajes.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/boton_volver.dart';
import '../../core/widgets/dialogo_confirmacion.dart';
import '../../core/widgets/encabezado_pantalla.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../view_models/capsulas_viewmodel.dart';
import 'formulario_capsula.dart';
import 'lista_capsulas.dart';
import 'tarjeta_capsula_leida.dart';

/// Cápsula Kaizen (Paso 14, bosquejo 08): "Nueva cápsula" y "Mis cápsulas".
///
/// - `/capsulas`: se elige el hábito entre los activos.
/// - `/capsulas/nueva?habito=…&objetivo=…`: se llega después de crear un hábito con cápsula; el hábito ya está
///   elegido y su nombre va bajo el título.
///
/// En el teléfono va todo en una columna (con la tarjeta del hábito arriba, cámara y galería); en escritorio y web, el
/// formulario a la izquierda y la lista a la derecha, y la cápsula abierta abajo. Ahí no hay foto (aviso ámbar).
class PantallaCapsulas extends StatefulWidget {
  const PantallaCapsulas({this.habitoId, this.objetivo, super.key});

  final String? habitoId;
  final int? objetivo;

  static const double anchoEscritorio = 900;
  static const double anchoMaximo = 1200;

  @override
  State<PantallaCapsulas> createState() => _PantallaCapsulasState();
}

class _PantallaCapsulasState extends State<PantallaCapsulas> {
  late final CapsulasViewModel _vm;
  final _mensaje = TextEditingController();

  @override
  void initState() {
    super.initState();
    _vm = CapsulasViewModel(
      capsulas: context.read<CapsulasRepository>(),
      habitos: context.read<HabitosRepository>(),
      fotos: context.read<ServicioFotos>(),
      reloj: context.read<Reloj>(),
      habitoFijo: widget.habitoId,
      objetivoInicial: widget.objetivo,
    );
    _vm.cargar.ejecutarConCopia();
  }

  @override
  void dispose() {
    _vm.dispose();
    _mensaje.dispose();
    super.dispose();
  }

  void _avisar(String texto) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _sellar() async {
    final objetivo = _vm.objetivo;
    await _vm.sellar.ejecutar();
    if (!mounted) {
      return;
    }
    final t = AppLocalizations.of(context);
    switch (_vm.sellar.resultado) {
      case Exito():
        _mensaje.clear();
        _avisar(t.capSellada(objetivo));
      case Fallo(:final error):
        _avisar(mensajeDeError(error, t));
      case null:
        break;
    }
  }

  Future<void> _abrir(String id) async {
    await _vm.abrir.ejecutar(id);
    if (!mounted) {
      return;
    }
    if (_vm.abrir.resultado case Fallo(:final error)) {
      // 409 `capsula-sellada`: "Racha 9 de 30".
      _avisar(mensajeDeError(error, AppLocalizations.of(context)));
    }
  }

  Future<void> _foto(FuenteFoto fuente) async {
    final t = AppLocalizations.of(context);
    final camara = fuente == FuenteFoto.camara;
    final r = await _vm.agregarFoto(
      fuente,
      // Antes de pedir el permiso del sistema se explica para qué es (permiso en contexto).
      explicar: () => DialogoConfirmacion.mostrar(
        context,
        titulo: camara ? t.capPermisoCamaraTitulo : t.capPermisoGaleriaTitulo,
        mensaje: camara ? t.capPermisoCamaraMensaje : t.capPermisoGaleriaMensaje,
        textoConfirmar: t.capPermisoContinuar,
      ),
    );
    if (!mounted) {
      return;
    }
    switch (r) {
      case ResultadoFoto.agregada:
        _avisar(t.capFotoAgregada);
      case ResultadoFoto.sinPermiso:
        _avisar(t.capSinPermiso);
      case ResultadoFoto.negadoParaSiempre:
        final ajustes = await DialogoConfirmacion.mostrar(
          context,
          titulo: t.capPermisoNegadoTitulo,
          mensaje: t.capPermisoNegadoMensaje,
          textoConfirmar: t.capAbrirAjustes,
        );
        if (ajustes) {
          await _vm.abrirAjustes();
        }
      case ResultadoFoto.cancelada:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, limites) {
        final ancho = limites.maxWidth >= PantallaCapsulas.anchoEscritorio;
        return ListenableBuilder(
          listenable: Listenable.merge([_vm, _vm.cargar, _vm.sellar, _vm.abrir]),
          builder: (context, _) {
            final fijo = widget.habitoId;
            final Widget encabezado = fijo == null
                ? EncabezadoPantalla(titulo: t.tituloCapsulas, subtitulo: t.subtituloCapsulas)
                // Después de crear el hábito: "Nueva cápsula" con el nombre del hábito (nunca su id).
                : EncabezadoInterno(
                    titulo: t.tituloNuevaCapsula,
                    subtitulo: _vm.habito?.nombre ?? t.subtituloCapsulas,
                    respaldo: Rutas.habito(fijo),
                  );
            final List<Widget> cuerpo;
            if (_vm.cargar.error case final error? when !_vm.cargado) {
              cuerpo = [EstadoError(mensaje: mensajeDeError(error, t), onReintentar: _vm.cargar.ejecutar)];
            } else if (!_vm.cargado) {
              cuerpo = [const EstadoCargando()];
            } else {
              final formulario = FormularioCapsula(
                vm: _vm,
                controlador: _mensaje,
                conTarjetaHabito: !ancho,
                onSellar: _sellar,
                onFoto: _foto,
              );
              final lista = ListaCapsulas(vm: _vm, onAbrir: _abrir);
              final leida = _vm.leida;
              final tarjetaLeida = leida == null
                  ? null
                  : TarjetaCapsulaLeida(
                      key: ValueKey('leida-${leida.capsula.id}'),
                      leida: leida,
                      onCerrar: _vm.cerrarLeida,
                    );
              cuerpo = ancho
                  ? [
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: TarjetaKaizen(child: formulario)),
                            const SizedBox(width: KaizenMedidas.e16),
                            Expanded(child: TarjetaKaizen(child: lista)),
                          ],
                        ),
                      ),
                      if (tarjetaLeida != null) ...[const SizedBox(height: KaizenMedidas.e16), tarjetaLeida],
                    ]
                  : [
                      formulario,
                      const SizedBox(height: KaizenMedidas.e24),
                      if (tarjetaLeida != null) ...[tarjetaLeida, const SizedBox(height: KaizenMedidas.e16)],
                      lista,
                    ];
            }
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: PantallaCapsulas.anchoMaximo),
                child: ListView(
                  padding: ancho
                      ? const EdgeInsets.fromLTRB(KaizenMedidas.e32, 28, KaizenMedidas.e32, KaizenMedidas.e32)
                      : const EdgeInsets.fromLTRB(
                          KaizenMedidas.e20,
                          KaizenMedidas.e24,
                          KaizenMedidas.e20,
                          KaizenMedidas.e32,
                        ),
                  children: [
                    encabezado,
                    const SizedBox(height: KaizenMedidas.e16),
                    ...cuerpo,
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
