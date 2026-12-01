import 'dart:async';

/// **Carga instantánea**: muestra lo guardado y actualiza por detrás (*stale-while-revalidate*).
///
/// Al abrir una pantalla, su ViewModel corre la misma carga dos veces (`Command0.ejecutarConCopia`):
///
/// 1. **Dentro de [desdeLaCopia]**, sin red: el cliente de la API responde con la última respuesta de esta sesión
///    (memoria) y los repositorios con copia local usan la de la base del dispositivo. Tarda milisegundos, así que la
///    pantalla aparece con datos en lugar de "cargando". Si no hay copia de algo, esa parte falla y la pantalla
///    espera al paso 2, como antes.
/// 2. **La carga normal** contra el servidor. Cuando llega, la pantalla se actualiza sola.
///
/// En el paso 1 nada sale a la red, nada se escribe en la base local y no se avisa "Sin conexión".
///
/// Se marca con una zona de Dart, para no cambiar la firma de cada repositorio: las continuaciones de un `await`
/// corren en la zona donde se pidieron, así que toda la carga del paso 1 la ve.
const Symbol _clave = #kaizenDesdeLaCopia;

/// `true` mientras se corre el paso 1 (solo copia, sin red).
bool get enCopiaPrevia => Zone.current[_clave] == true;

/// Corre [accion] sin red: solo con la memoria del cliente de la API y la copia local.
Future<T> desdeLaCopia<T>(Future<T> Function() accion) => runZoned(accion, zoneValues: {_clave: true});
