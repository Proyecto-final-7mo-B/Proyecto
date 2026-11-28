import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/services/servicio_sesion.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/estado_sesion.dart';
import '../../../routing/rutas.dart';
import '../tema/colores.dart';
import '../tema/iconos.dart';
import '../tema/medidas.dart';
import '../widgets/icono_escalera.dart';
import '../widgets/logo_kaizen.dart';
import 'destinos.dart';
import 'plataforma.dart';

/// Menú lateral del teléfono (revisión de Jael, 27-nov): reúne en un solo lugar lo que no cabe en la barra inferior
/// (que se queda con 5 destinos, como pide Material 3) y que antes estaba repartido entre Hoy, Perfil y el detalle
/// del hábito: Escalera, Cápsulas, Logros, Mi semana, Acerca de Kaizen y la cuenta (Perfil, Notificaciones,
/// Privacidad y Cerrar sesión). Se abre con el botón ☰ de cada pantalla principal.
///
/// Los accesos de contexto se quedan donde estaban ("Ver escalera" en el hábito, "Último logro" en Hoy): el menú los
/// reúne, no los quita.
class MenuMovil extends InheritedWidget {
  const MenuMovil({required this.abrir, required super.child, super.key});

  /// Abre el menú lateral.
  final VoidCallback abrir;

  /// `null` fuera del shell del teléfono (escritorio y web no tienen menú: tienen el riel o la barra superior).
  static MenuMovil? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MenuMovil>();

  @override
  bool updateShouldNotify(MenuMovil oldWidget) => false;
}

/// El botón ☰. Solo se ve dentro del shell del teléfono.
class BotonMenu extends StatelessWidget {
  const BotonMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final menu = MenuMovil.maybeOf(context);
    if (menu == null) {
      return const SizedBox.shrink();
    }
    return IconButton(
      key: const ValueKey('boton-menu'),
      tooltip: AppLocalizations.of(context).menuAbrir,
      onPressed: menu.abrir,
      icon: const Icon(Icons.menu),
    );
  }
}

/// Las opciones del menú, por grupo. `icono` nulo = la escalera dibujada.
typedef GrupoMenu = ({String titulo, List<Destino> destinos});

List<GrupoMenu> gruposDelMenu({required AppLocalizations t, required Plataforma plataforma, required bool esAdmin}) => [
  (
    titulo: t.menuSecciones,
    destinos: [
      Destino(ruta: Rutas.escalera, etiqueta: t.tituloEscalera),
      Destino(ruta: Rutas.capsulas, etiqueta: t.navCapsulas, icono: KaizenIconos.capsulas),
      Destino(ruta: Rutas.logros, etiqueta: t.navLogros, icono: KaizenIconos.logros),
      Destino(ruta: Rutas.miSemana, etiqueta: t.tituloMiSemana, icono: Icons.date_range_outlined),
      Destino(ruta: Rutas.acerca, etiqueta: t.tituloAcerca, icono: KaizenIconos.acerca),
      if (esAdmin && plataforma.permiteAdmin)
        Destino(ruta: Rutas.admin, etiqueta: t.navAdmin, icono: KaizenIconos.admin),
    ],
  ),
  (
    titulo: t.menuCuenta,
    destinos: [
      Destino(ruta: Rutas.perfil, etiqueta: t.navPerfil, icono: KaizenIconos.perfil),
      Destino(ruta: Rutas.notificaciones, etiqueta: t.tituloNotificaciones, icono: KaizenIconos.recordatorio),
      Destino(ruta: Rutas.privacidad, etiqueta: t.tituloPrivacidad, icono: Icons.privacy_tip_outlined),
    ],
  ),
];

/// El panel del menú: la marca y el usuario, los grupos de opciones y Cerrar sesión al final.
class MenuLateral extends StatelessWidget {
  const MenuLateral({required this.ubicacion, super.key});

  /// Para marcar la opción en la que está el usuario.
  final String ubicacion;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final sesion = context.watch<EstadoSesion>();
    final grupos = gruposDelMenu(t: t, plataforma: PlataformaApp.de(context), esAdmin: sesion.esAdmin);

    void ir(String ruta) {
      Navigator.of(context).pop(); // cierra el menú
      context.push(ruta);
    }

    return Drawer(
      key: const ValueKey('menu-lateral'),
      backgroundColor: KaizenColores.superficie,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KaizenMedidas.e20,
                KaizenMedidas.e20,
                KaizenMedidas.e20,
                KaizenMedidas.e8,
              ),
              child: Row(
                children: [
                  const LogoKaizen(conNombre: true),
                  const Spacer(),
                  IconButton(
                    tooltip: t.menuCerrar,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            if (sesion.usuario case final u?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: KaizenMedidas.e20),
                child: Text(u.nombre, style: texto.titleSmall!.copyWith(color: KaizenColores.textoSecundario)),
              ),
            const SizedBox(height: KaizenMedidas.e8),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: KaizenMedidas.e12),
                children: [
                  for (final g in grupos) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        KaizenMedidas.e12,
                        KaizenMedidas.e16,
                        KaizenMedidas.e12,
                        KaizenMedidas.e4,
                      ),
                      child: Semantics(header: true, child: Text(g.titulo, style: texto.labelLarge)),
                    ),
                    for (final d in g.destinos)
                      ListTile(
                        key: ValueKey('menu-${d.ruta}'),
                        leading: d.icono == null ? const IconoEscalera(tamano: 22) : Icon(d.icono),
                        title: Text(d.etiqueta),
                        selected: Rutas.dentroDe(ubicacion, d.ruta),
                        selectedTileColor: KaizenColores.azul100,
                        shape: const RoundedRectangleBorder(borderRadius: KaizenMedidas.bordeControl),
                        onTap: () => ir(d.ruta),
                      ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              key: const ValueKey('menu-salir'),
              contentPadding: const EdgeInsets.symmetric(horizontal: KaizenMedidas.e24),
              leading: const Icon(Icons.logout),
              title: Text(t.cerrarSesion),
              onTap: () async {
                Navigator.of(context).pop();
                await context.read<ServicioSesion>().salir();
                if (context.mounted) {
                  context.go(Rutas.login);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
