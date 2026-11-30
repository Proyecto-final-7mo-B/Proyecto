import 'package:flutter/foundation.dart';

import 'servicio_fotos.dart';
import 'servicio_fotos_dispositivo.dart';

/// Cámara y galería solo en Android e iOS; en escritorio la cápsula se sella solo con el mensaje.
ServicioFotos crearServicioFotos() =>
    defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS
    ? ServicioFotosDispositivo()
    : ServicioFotosEnMemoria();
