# Paso 18a · Carga instantánea al cambiar de pestaña

**Estado:** terminado · **Fecha:** 30-nov-2026 · **Contrato:** sin cambios · **IA:** asistido (Claude), revisado por Jael Contreras

## El problema

Con la app contra la API de producción (APK en modo API y la web), **cada cambio de pestaña tardaba 1–2 s** en
mostrar algo, y el Laboratorio un poco más. Dos causas:

1. **Primero la red, siempre.** Cada pantalla pedía sus datos al servidor y esperaba. La copia que ya se guarda en el
   dispositivo (base local del Paso 8) solo se usaba **sin conexión**.
2. **Cada pestaña empieza de cero.** El `ShellRoute` vuelve a crear la pantalla y su ViewModel en cada visita, así
   que se volvía a pedir todo aunque se hubiera visto hace 5 s. El Laboratorio hace 3 peticiones y las
   perspectivas vienen de MongoDB en el HomeLab (por WireGuard), que es el viaje más largo.

## La decisión: "muestra lo guardado y actualiza por detrás"

Al abrir una pantalla se ve **al momento** su última copia y, a la vez, se pide al servidor; cuando responde, la
pantalla se actualiza sola. Es el patrón *stale-while-revalidate* (RFC 5861), el mismo que usan los navegadores y las
bibliotecas de datos de las apps (SWR, React Query).

**Por qué:** las guías clásicas de tiempos de respuesta (Nielsen, 1993) ponen ~0.1 s como el límite para que algo se
sienta inmediato y ~1 s para no perder el hilo; 1–2 s de "cargando" en cada pestaña rompe esa sensación. Los datos de
Kaizen cambian poco entre dos visitas (casi siempre por el propio usuario), así que mostrar la copia y corregirla un
segundo después es seguro.

**Lo que se descartó:**
- *Mantener vivas las pestañas* (`StatefulShellRoute` con `IndexedStack`): también evita la espera, pero cambia el
  router y la recarga al volver (`RecargaAlVolver`), con más riesgo a 4 días de la entrega.
- *Caché con caducidad (TTL) sin pedir al servidor*: más rápido aún, pero podría mostrar datos viejos sin corregirlos
  (lo hecho desde la web, o lo que cambió el ETL).

## Cómo funciona

```
initState → cargar.ejecutarConCopia()
   1) desdeLaCopia(_cargar)  ── sin red ──▶ memoria del cliente de la API (esta sesión)
                                           └─ si no hay: copia de la base local (drift)
      si hay datos: la pantalla se ve (cargado = true); si no, sigue "cargando" como antes
   2) _cargar() normal ────── servidor ──▶ la pantalla se actualiza; la copia se renueva
```

- **`lib/utils/copia_previa.dart`**: `desdeLaCopia(...)` corre la carga en una *zona* de Dart marcada (`enCopiaPrevia`).
  Así no cambia la firma de ningún repositorio: todas las llamadas de esa carga "saben" que no deben salir a la red.
- **`ClienteApi`**: guarda la última respuesta de cada `GET` (ruta + parámetros, hasta 200, se descarta la menos
  usada). En la copia responde con ella, o `sinConexion` si no hay; las escrituras se rechazan sin salir. **Se borra al
  cerrar la sesión** (`GestorTokens.borrar`), para que otra cuenta en el mismo equipo nunca vea los datos de la
  anterior.
- **`leerConCache`**: en la copia prefiere la memoria (es igual o más nueva) y si no, la base local; no escribe en la
  base ni reporta la conexión.
- **`Command0.ejecutarConCopia()`**: corre los dos pasos. El resultado del primero no se guarda: un error solo se
  muestra si el servidor también falla. Un error de programación en el primer paso se reporta, pero no impide el
  segundo.
- **Aviso "Sin conexión"**: en el primer paso no se pidió nada a la red, así que no lo enciende ni lo apaga.
- **Modo *fake***: el "servidor" en memoria no se alcanza en el primer paso (responde `sinConexion` al momento), igual
  que la red real; por eso las pruebas de "si no carga, Reintentar" siguen igual.

**Pantallas con carga instantánea:** Hoy, Hábitos, detalle de un hábito, Recomendados, Progreso, Mi semana,
Laboratorio, Escalera, Cápsulas, Logros, Acerca de, y en escritorio/web el panel de admin e Indicadores.

**Sin ella, a propósito:** los formularios (Nuevo/Editar hábito, Perfil), porque el segundo paso podría pisar lo que
el usuario ya empezó a escribir, y Notificaciones, cuya carga reprograma los avisos del sistema.

Ajustes que pidió el cambio:
- Cápsulas y Laboratorio usaban `cargar.resultado == null` para "cargando": ahora tienen `cargado`, para no ocultar la
  copia mientras llega el servidor. Progreso, Cápsulas y Laboratorio solo muestran el error si no hay nada que ver.
- La Escalera asigna su estado al final de la carga (si el primer paso fallaba a la mitad, dejaba elegido otro hábito).
- Indicadores solo vuelve a pedir las PNG de Matplotlib si cambió la corrida del ETL (`generado_en`).
- **Pantallas que se cierran a media carga.** Al cambiar rápido de pestaña (o salir de la sesión) la carga del
  servidor puede terminar con la pantalla ya cerrada; la prueba de integración de navegación lo encontró ("used after
  being disposed"). Los ViewModels con carga instantánea llevan el *mixin* `AvisosSeguros`
  (`lib/utils/avisos_seguros.dart`) y `Command` ya no avisa ni empieza el segundo paso después de `dispose()`.

## Qué no resuelve

- **La primera visita** después de instalar o de iniciar sesión: todavía no hay copia, espera al servidor.
- El tiempo del servidor en sí (el Laboratorio sin copia depende del HomeLab).
- Al marcar un hábito en Hoy e ir a Progreso, por un instante se ve la cifra anterior y luego la nueva.

## Pruebas

- `test/unit/datos/carga_instantanea_test.dart` (8): memoria del cliente (sin red en la copia, parámetros en
  cualquier orden, escrituras rechazadas, se olvida al cerrar sesión, límite de 200), `leerConCache` en la copia,
  `Command0.ejecutarConCopia`, y Hábitos con un servidor lento: la lista se ve al momento y se actualiza al responder.
- `admin_viewmodels_test`: las PNG no se vuelven a pedir en la misma corrida del ETL.
- `flutter test`: **886 en verde** (+8). Integración en Linux: admin, sin conexión, Hoy, Hábitos, Progreso,
  Laboratorio, Escalera, Cápsulas y Logros en verde.

## Fuentes

- M. Nottingham, *RFC 5861: HTTP Cache-Control Extensions for Stale Content*, IETF, 2010.
- J. Nielsen, *Usability Engineering*, cap. 5 ("Response times: the three important limits"), Morgan Kaufmann, 1993.

## Archivos

| Archivo | Qué |
|---|---|
| `lib/utils/copia_previa.dart` | `desdeLaCopia` y `enCopiaPrevia` (nuevo) |
| `lib/utils/command.dart` | `Command0.ejecutarConCopia()` |
| `lib/data/services/api/cliente_api.dart` | Memoria de la sesión de los `GET` |
| `lib/data/services/gestor_tokens.dart` | `alBorrar`: la memoria se borra al cerrar sesión |
| `lib/data/repositories/cache.dart` | `leerConCache` en la copia |
| `lib/config/dependencias.dart` | El aviso de conexión ignora la copia |
| `lib/data/fake/datos_demo.dart` | El servidor *fake* no se alcanza en la copia |
| 13 pantallas (`initState`) | `ejecutarConCopia()` en lugar de `ejecutar()` |
| ViewModels de Cápsulas, Laboratorio, Escalera e Indicadores | `cargado`, carga atómica y PNG por corrida |
| `lib/utils/avisos_seguros.dart` | No avisar después de desechar (12 ViewModels) |
| `test/unit/datos/carga_instantanea_test.dart` | Las 8 pruebas nuevas |
