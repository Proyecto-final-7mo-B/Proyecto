import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app.dart';
import 'config/dependencias.dart';
import 'config/entorno.dart';
import 'routing/estado_sesion.dart';
import 'utils/paises_estados.dart';

Future<void> main() async {
  // En web, direcciones normales (`/hoy`, `/restablecer?token=…`) en lugar de `/#/hoy`: el enlace del correo de
  // recuperación apunta a `/restablecer`, y Nginx devuelve `index.html` para cualquier ruta de la app. En las demás
  // plataformas no hace nada.
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final entorno = Entorno.actual();
  final catalogo = await CatalogoRegiones.cargar();
  final dependencias = Dependencias.desdeEntorno(entorno, catalogo: catalogo);
  final sesion = EstadoSesion();
  final servicio = dependencias.crearServicioSesion(sesion);
  // Si quedó una sesión guardada, la abre antes de mostrar la primera pantalla (sin red, con el usuario guardado).
  await servicio.restaurar();
  runApp(KaizenApp(entorno: entorno, dependencias: dependencias, sesion: sesion, servicioSesion: servicio));
}
