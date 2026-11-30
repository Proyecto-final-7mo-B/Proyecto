import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../config/entorno.dart';
import '../l10n/gen/app_localizations.dart';
import '../ui/acerca/widgets/pantalla_acerca.dart';
import '../ui/auth/widgets/pantalla_entrar.dart';
import '../ui/auth/widgets/pantalla_restablecer.dart';
import '../ui/core/adaptativo/plataforma.dart';
import '../ui/core/adaptativo/shell_adaptativo.dart';
import '../ui/dev/galeria_componentes.dart';
import '../ui/habitos/widgets/pantalla_detalle_habito.dart';
import '../ui/habitos/widgets/pantalla_formulario_habito.dart';
import '../ui/habitos/widgets/pantalla_habitos.dart';
import '../ui/habitos/widgets/pantalla_recomendados.dart';
import '../ui/capsulas/widgets/pantalla_capsulas.dart';
import '../ui/cuenta/widgets/pantalla_perfil.dart';
import '../ui/cuenta/widgets/pantalla_privacidad.dart';
import '../ui/escalera/widgets/pantalla_escalera.dart';
import '../ui/laboratorio/widgets/pantalla_laboratorio.dart';
import '../ui/progreso/widgets/pantalla_mi_semana.dart';
import '../ui/progreso/widgets/pantalla_progreso.dart';
import '../ui/hoy/widgets/pantalla_hoy.dart';
import '../ui/logros/widgets/pantalla_logros.dart';
import '../ui/notificaciones/widgets/pantalla_notificaciones.dart';
import '../ui/provisional/pantallas_provisionales.dart';
import 'estado_sesion.dart';
import 'guardas.dart';
import 'rutas.dart';

/// Router de la app. Las pantallas con sesión van dentro del *shell* adaptativo (barra inferior, riel o barra
/// superior); el login, restablecer y la galería van solas. Cuando cambia la sesión se vuelven a evaluar las guardas.
GoRouter crearRouter({
  required EstadoSesion sesion,
  required Plataforma plataforma,
  required Entorno entorno,
  required bool herramientasDev,
  String ubicacionInicial = Rutas.hoy,
}) {
  /// Página sin animación: cambiar de sección no debe "deslizar" toda la pantalla.
  GoRouterPageBuilder provisional(
    String Function(AppLocalizations t) titulo,
    int paso, {
    String? Function(GoRouterState estado)? detalle,
    List<Widget> Function()? acciones,
  }) {
    return (context, estado) => NoTransitionPage<void>(
      key: estado.pageKey,
      child: PantallaProvisional(
        titulo: titulo(AppLocalizations.of(context)),
        paso: paso,
        detalle: detalle?.call(estado),
        acciones: acciones?.call() ?? const [],
      ),
    );
  }

  return GoRouter(
    initialLocation: ubicacionInicial,
    refreshListenable: sesion,
    redirect: (context, estado) =>
        redirigir(ubicacion: estado.uri, sesion: sesion, plataforma: plataforma, herramientasDev: herramientasDev),
    errorBuilder: (context, estado) => const PantallaNoEncontrada(),
    routes: [
      GoRoute(
        path: Rutas.login,
        builder: (context, estado) =>
            PantallaEntrar(cuentasDePrueba: entorno.usaFakes && herramientasDev, herramientasDev: herramientasDev),
      ),
      GoRoute(
        path: Rutas.restablecer,
        builder: (context, estado) => PantallaRestablecer(token: estado.uri.queryParameters['token']),
      ),
      GoRoute(path: Rutas.componentes, builder: (context, estado) => const GaleriaComponentes()),
      ShellRoute(
        builder: (context, estado, hijo) => ShellAdaptativo(ubicacion: estado.uri.path, child: hijo),
        routes: [
          GoRoute(
            path: Rutas.hoy,
            pageBuilder: (context, estado) => NoTransitionPage<void>(key: estado.pageKey, child: const PantallaHoy()),
          ),
          GoRoute(
            path: Rutas.habitos,
            pageBuilder: (context, estado) =>
                NoTransitionPage<void>(key: estado.pageKey, child: const PantallaHabitos()),
            routes: [
              GoRoute(
                path: 'nuevo',
                pageBuilder: (context, estado) =>
                    NoTransitionPage<void>(key: estado.pageKey, child: const PantallaRecomendados()),
                routes: [
                  GoRoute(
                    path: 'personalizado',
                    pageBuilder: (context, estado) =>
                        NoTransitionPage<void>(key: estado.pageKey, child: const PantallaFormularioHabito()),
                  ),
                ],
              ),
              GoRoute(
                path: ':id',
                pageBuilder: (context, estado) => NoTransitionPage<void>(
                  key: estado.pageKey,
                  child: PantallaDetalleHabito(habitoId: estado.pathParameters['id']!),
                ),
                routes: [
                  GoRoute(
                    path: 'editar',
                    pageBuilder: (context, estado) => NoTransitionPage<void>(
                      key: estado.pageKey,
                      child: PantallaFormularioHabito(habitoId: estado.pathParameters['id']),
                    ),
                  ),
                  GoRoute(
                    path: 'escalera',
                    pageBuilder: (context, estado) => NoTransitionPage<void>(
                      key: estado.pageKey,
                      child: PantallaEscalera(habitoId: estado.pathParameters['id']),
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: Rutas.progreso,
            pageBuilder: (context, estado) =>
                NoTransitionPage<void>(key: estado.pageKey, child: const PantallaProgreso()),
            routes: [
              GoRoute(
                path: 'semana',
                pageBuilder: (context, estado) =>
                    NoTransitionPage<void>(key: estado.pageKey, child: const PantallaMiSemana()),
              ),
            ],
          ),
          GoRoute(
            path: Rutas.escalera,
            pageBuilder: (context, estado) =>
                NoTransitionPage<void>(key: estado.pageKey, child: const PantallaEscalera()),
          ),
          GoRoute(
            path: Rutas.laboratorio,
            pageBuilder: (context, estado) =>
                NoTransitionPage<void>(key: estado.pageKey, child: const PantallaLaboratorio()),
          ),
          GoRoute(
            path: Rutas.capsulas,
            pageBuilder: (context, estado) =>
                NoTransitionPage<void>(key: estado.pageKey, child: const PantallaCapsulas()),
            routes: [
              GoRoute(
                path: 'nueva',
                // Después de crear un hábito con cápsula: el hábito y el objetivo ya vienen elegidos (Paso 14).
                pageBuilder: (context, estado) => NoTransitionPage<void>(
                  key: estado.pageKey,
                  child: PantallaCapsulas(
                    habitoId: estado.uri.queryParameters['habito'],
                    objetivo: int.tryParse(estado.uri.queryParameters['objetivo'] ?? ''),
                  ),
                ),
              ),
            ],
          ),
          GoRoute(
            path: Rutas.logros,
            pageBuilder: (context, estado) =>
                NoTransitionPage<void>(key: estado.pageKey, child: const PantallaLogros()),
          ),
          GoRoute(
            path: Rutas.acerca,
            pageBuilder: (context, estado) =>
                NoTransitionPage<void>(key: estado.pageKey, child: const PantallaAcerca()),
          ),
          GoRoute(
            path: Rutas.perfil,
            pageBuilder: (context, estado) =>
                NoTransitionPage<void>(key: estado.pageKey, child: const PantallaPerfil()),
            routes: [
              GoRoute(
                path: 'privacidad',
                pageBuilder: (context, estado) =>
                    NoTransitionPage<void>(key: estado.pageKey, child: const PantallaPrivacidad()),
              ),
              GoRoute(
                path: 'notificaciones',
                pageBuilder: (context, estado) =>
                    NoTransitionPage<void>(key: estado.pageKey, child: const PantallaNotificaciones()),
              ),
            ],
          ),
          GoRoute(
            path: Rutas.admin,
            pageBuilder: provisional((t) => t.tituloAdmin, 14),
            routes: [GoRoute(path: 'indicadores', pageBuilder: provisional((t) => t.tituloIndicadores, 14))],
          ),
        ],
      ),
    ],
  );
}
