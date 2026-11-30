import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../routing/rutas.dart';
import '../core/widgets/estados.dart';

// Las pantallas provisionales del Paso 3 ("llega en el paso N") ya no existen: la última (Admin) se reemplazó en el
// Paso 17. Aquí queda solo la de una ruta que no existe.

/// Ruta que no existe.
class PantallaNoEncontrada extends StatelessWidget {
  const PantallaNoEncontrada({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      body: EstadoVacio(
        icono: Icons.explore_off_outlined,
        titulo: t.paginaNoEncontrada,
        accion: FilledButton(onPressed: () => context.go(Rutas.hoy), child: Text(t.irAHoy)),
      ),
    );
  }
}
