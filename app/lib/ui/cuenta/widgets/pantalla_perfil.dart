import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/cuenta/cuenta_repository.dart';
import '../../../data/services/api/errores_api.dart';
import '../../../data/services/servicio_sesion.dart';
import '../../../domain/models/usuario.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/rutas.dart';
import '../../../utils/fechas.dart';
import '../../../utils/paises_estados.dart';
import '../../../utils/validadores.dart';
import '../../core/adaptativo/plataforma.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/iconos.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/avatar_usuario.dart';
import '../../core/widgets/campo_validado.dart';
import '../../core/widgets/encabezado_pantalla.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../view_models/perfil_viewmodel.dart';
import 'dialogo_contrasena.dart';

/// `/perfil` (Paso 16; no hay bosquejo: sigue el sistema de diseño): quién eres en Kaizen, cambiar tu nombre y tu
/// contraseña, entrar a Privacidad (ARCO), Mis avisos, Logros y Acerca de, y cerrar sesión.
class PantallaPerfil extends StatefulWidget {
  const PantallaPerfil({super.key});

  static const double anchoMaximo = 760;

  @override
  State<PantallaPerfil> createState() => _PantallaPerfilState();
}

class _PantallaPerfilState extends State<PantallaPerfil> {
  late final PerfilViewModel _vm;
  final _nombre = TextEditingController();
  final _formNombre = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _vm = PerfilViewModel(
      cuenta: context.read<CuentaRepository>(),
      catalogo: context.read<CatalogoRegiones?>(),
      alCambiarNombre: context.read<ServicioSesion>().nombreCambiado,
    );
    _cargar();
  }

  Future<void> _cargar() async {
    await _vm.cargar.ejecutar();
    if (mounted && _vm.cuenta != null) {
      _nombre.text = _vm.cuenta!.nombre;
    }
  }

  @override
  void dispose() {
    _vm.dispose();
    _nombre.dispose();
    super.dispose();
  }

  void _avisar(String texto) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _guardarNombre() async {
    if (!(_formNombre.currentState?.validate() ?? false)) {
      return;
    }
    final t = AppLocalizations.of(context);
    await _vm.guardarNombre.ejecutar(_nombre.text);
    if (!mounted) {
      return;
    }
    if (_vm.guardarNombre.error case final error?) {
      // El 422 del nombre sale junto al campo; lo demás (sin red, sesión…), en un aviso.
      if (error.tipo != TipoError.validacion) {
        _avisar(mensajeDeError(error, t));
      }
    } else {
      _nombre.text = _vm.cuenta!.nombre;
      _avisar(t.perfilNombreGuardado);
    }
  }

  Future<void> _cambiarContrasena(Cuenta cuenta) async {
    final t = AppLocalizations.of(context);
    final cambiada = await DialogoContrasena.mostrar(context, comando: _vm.cambiarContrasena, correo: cuenta.email);
    if (cambiada && mounted) {
      _avisar(t.perfilContrasenaCambiada);
    }
  }

  Future<void> _salir() async {
    await context.read<ServicioSesion>().salir();
    if (mounted) {
      context.go(Rutas.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, limites) {
        final ancho = limites.maxWidth >= 600;
        return ListenableBuilder(
          listenable: Listenable.merge([_vm, _vm.cargar, _vm.guardarNombre]),
          builder: (context, _) {
            final cuenta = _vm.cuenta;
            if (cuenta == null) {
              if (_vm.cargar.error case final error?) {
                return EstadoError(mensaje: mensajeDeError(error, t), onReintentar: _cargar);
              }
              return const EstadoCargando();
            }
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: PantallaPerfil.anchoMaximo),
                child: ListView(
                  key: const ValueKey('lista-perfil'),
                  padding: ancho
                      ? const EdgeInsets.fromLTRB(KaizenMedidas.e32, 28, KaizenMedidas.e32, KaizenMedidas.e32)
                      : const EdgeInsets.fromLTRB(
                          KaizenMedidas.e20,
                          KaizenMedidas.e24,
                          KaizenMedidas.e20,
                          KaizenMedidas.e32,
                        ),
                  children: [
                    EncabezadoPantalla(titulo: t.tituloPerfil, subtitulo: t.perfilSubtitulo),
                    const SizedBox(height: KaizenMedidas.e20),
                    _Resumen(cuenta: cuenta, pais: _vm.nombrePais!, region: _vm.nombreRegionCuenta!),
                    const SizedBox(height: KaizenMedidas.e16),
                    _TarjetaNombre(form: _formNombre, controller: _nombre, vm: _vm, onGuardar: _guardarNombre),
                    const SizedBox(height: KaizenMedidas.e16),
                    _TarjetaSeguridad(onCambiar: () => _cambiarContrasena(cuenta)),
                    const SizedBox(height: KaizenMedidas.e16),
                    _Entradas(movil: PlataformaApp.de(context) == Plataforma.movil),
                    const SizedBox(height: KaizenMedidas.e24),
                    OutlinedButton.icon(
                      key: const ValueKey('boton-cerrar-sesion'),
                      onPressed: _salir,
                      icon: const Icon(Icons.logout),
                      label: Text(t.cerrarSesion),
                    ),
                    if (PlataformaApp.de(context) == Plataforma.web) ...[
                      const SizedBox(height: KaizenMedidas.e8),
                      Text(
                        t.perfilSesionWeb,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: KaizenColores.textoSecundario),
                      ),
                    ],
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

/// Avatar, nombre, correo, país y región, y desde cuándo está en Kaizen.
class _Resumen extends StatelessWidget {
  const _Resumen({required this.cuenta, required this.pais, required this.region});

  final Cuenta cuenta;
  final String pais;
  final String region;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final f = cuenta.fechaRegistro.toLocal();
    final inicial = cuenta.nombre.trim().isEmpty
        ? '?'
        : String.fromCharCode(cuenta.nombre.trim().runes.first).toUpperCase();
    return TarjetaKaizen(
      key: const ValueKey('resumen-cuenta'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AvatarUsuario(inicial: inicial, lado: 56),
              const SizedBox(width: KaizenMedidas.e16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cuenta.nombre, style: texto.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                    Text(
                      cuenta.email,
                      style: texto.bodyMedium?.copyWith(color: KaizenColores.textoSecundario),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: KaizenMedidas.e16),
          Wrap(
            spacing: KaizenMedidas.e8,
            runSpacing: KaizenMedidas.e8,
            children: [
              _Dato(etiqueta: t.perfilPais, valor: pais),
              _Dato(etiqueta: t.perfilRegion, valor: region),
              if (cuenta.rol == RolUsuario.admin) _Dato(etiqueta: t.perfilAdmin, valor: null),
            ],
          ),
          const SizedBox(height: KaizenMedidas.e12),
          Text(
            t.perfilDesde('${Fechas.diaYMes(f.day, f.month)} de ${f.year}'),
            style: texto.bodySmall?.copyWith(color: KaizenColores.textoSecundario),
          ),
        ],
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String? valor;

  @override
  Widget build(BuildContext context) {
    final estilo = Theme.of(context).textTheme.labelMedium;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: KaizenMedidas.e12, vertical: 6),
      decoration: BoxDecoration(
        color: KaizenColores.azul50,
        borderRadius: BorderRadius.circular(KaizenMedidas.radioCelda),
      ),
      child: Text(
        valor == null ? etiqueta : '$etiqueta: $valor',
        style: estilo?.copyWith(color: KaizenColores.marino800),
      ),
    );
  }
}

class _TarjetaNombre extends StatelessWidget {
  const _TarjetaNombre({required this.form, required this.controller, required this.vm, required this.onGuardar});

  final GlobalKey<FormState> form;
  final TextEditingController controller;
  final PerfilViewModel vm;
  final VoidCallback onGuardar;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final error = vm.guardarNombre.error;
    return TarjetaKaizen(
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.perfilTuNombre, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: KaizenMedidas.e12),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, valor, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CampoValidado(
                    key: const ValueKey('campo-nombre'),
                    etiqueta: t.perfilNombreEtiqueta,
                    controller: controller,
                    ayuda: t.perfilNombreAyuda,
                    autocompletar: const [AutofillHints.name],
                    validador: validadorDe(Validadores.nombreUsuario, t),
                    errorServidor: error?.tipo == TipoError.validacion ? error!.errorDe('nombre') : null,
                    onCambio: (_) => vm.guardarNombre.limpiar(),
                    onEnviar: (_) => onGuardar(),
                  ),
                  const SizedBox(height: KaizenMedidas.e12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      key: const ValueKey('boton-guardar-nombre'),
                      onPressed: vm.guardarNombre.ejecutando || !vm.puedeGuardarNombre(valor.text) ? null : onGuardar,
                      child: Text(t.perfilGuardarNombre),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: KaizenMedidas.e12),
            Text(
              t.perfilCorreoPaisNota,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: KaizenColores.textoSecundario),
            ),
          ],
        ),
      ),
    );
  }
}

class _TarjetaSeguridad extends StatelessWidget {
  const _TarjetaSeguridad({required this.onCambiar});

  final VoidCallback onCambiar;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return TarjetaKaizen(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.perfilSeguridad, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: KaizenMedidas.e8),
          Text(t.perfilContrasenaTexto, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: KaizenMedidas.e12),
          OutlinedButton.icon(
            key: const ValueKey('boton-cambiar-contrasena-perfil'),
            onPressed: onCambiar,
            icon: const Icon(KaizenIconos.candado),
            label: Text(t.perfilCambiarContrasena),
          ),
        ],
      ),
    );
  }
}

/// Privacidad, Mis avisos (solo en el teléfono: en escritorio y web no hay avisos), Logros y Acerca de.
class _Entradas extends StatelessWidget {
  const _Entradas({required this.movil});

  final bool movil;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final entradas = [
      (
        clave: 'entrada-privacidad',
        icono: Icons.privacy_tip_outlined,
        titulo: t.perfilPrivacidadEntrada,
        detalle: t.perfilPrivacidadDetalle,
        ruta: Rutas.privacidad,
      ),
      if (movil)
        (
          clave: 'entrada-avisos',
          icono: KaizenIconos.recordatorio,
          titulo: t.tituloNotificaciones,
          detalle: t.perfilAvisosDetalle,
          ruta: Rutas.notificaciones,
        ),
      (
        clave: 'entrada-logros',
        icono: KaizenIconos.logros,
        titulo: t.tituloLogros,
        detalle: t.perfilLogrosDetalle,
        ruta: Rutas.logros,
      ),
      (
        clave: 'entrada-acerca',
        icono: KaizenIconos.acerca,
        titulo: t.tituloAcerca,
        detalle: t.perfilAcercaDetalle,
        ruta: Rutas.acerca,
      ),
    ];
    return TarjetaKaizen(
      relleno: const EdgeInsets.symmetric(vertical: KaizenMedidas.e8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(KaizenMedidas.e16, KaizenMedidas.e8, KaizenMedidas.e16, 0),
            child: Text(t.perfilMas, style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final e in entradas)
            ListTile(
              key: ValueKey(e.clave),
              leading: Icon(e.icono, color: KaizenColores.marino800),
              title: Text(e.titulo),
              subtitle: Text(e.detalle),
              trailing: const Icon(KaizenIconos.siguiente),
              onTap: () => context.push(e.ruta),
            ),
        ],
      ),
    );
  }
}
