# Pruebas funcionales en las plataformas

- **Versión probada:** release [`entrega-final`](https://github.com/Proyecto-final-7mo-B/Proyecto/releases/tag/entrega-final)
  (commit `5909ad4`), contra la API de producción
- **Windows:** probó Jesus Angel Vazquez Sanchez el 3-dic-2026, con el `kaizen.exe` del release, en Windows 11 x64
- **Android, Linux y web:** las capturas están al final del **reporte técnico final** y en la
  [página de presentación](https://https-contreras.github.io/Entrega_Kaizen/) del proyecto, donde también se descarga el reporte

Estas pruebas son **manuales**, con la app instalada como la usaría una persona. Complementan las automáticas (unitarias,
de widgets, *goldens* y de integración en `integration_test/`), que corren en cada PR.

## Windows

| # | Caso | Pasos | Resultado esperado | Resultado | Captura |
|---|---|---|---|---|---|
| F1 | Instalar y abrir | Descomprimir `Kaizen-windows-x64.zip` y abrir `kaizen.exe` | Abre en la pantalla de entrada | ✓ | [entrada](pruebas_funcionales/windows_entrada.png) |
| F2 | Iniciar sesión | Entrar con una cuenta de prueba | Llega a Hoy con su nombre abajo a la izquierda | ✓ | [hoy](pruebas_funcionales/windows_hoy.png) |
| F3 | Marcar el día | Hoy → marcar los hábitos | "2 de 2", la racha sube y el calendario marca el día | ✓ | [hoy](pruebas_funcionales/windows_hoy.png) |
| F4 | Hábitos | Abrir la lista de hábitos | Cada hábito con su meta, frecuencia y racha | ✓ | [hábitos](pruebas_funcionales/windows_habitos.png) |
| F5 | Progreso | Abrir Progreso (semana) | Cumplimiento, rachas por categoría y avance por hábito | ✓ | [progreso](pruebas_funcionales/windows_progreso.png) |
| F6 | Escalera | Abrir la Escalera de un hábito | Nivel actual, reglas de ajuste e historial | ✓ | [escalera](pruebas_funcionales/windows_escalera.png) |
| F7 | Laboratorio | Registrar ánimo y energía | "Guardada hoy"; sin patrones hasta tener 14 días de datos | ✓ | [laboratorio](pruebas_funcionales/windows_laboratorio.png) |
| F8 | Cápsula del tiempo | Ver y crear una cápsula | La cápsula sellada aparece con su avance; en escritorio se avisa que la foto solo se agrega desde el teléfono | ✓ | [cápsulas](pruebas_funcionales/windows_capsulas.png) |
| F9 | Logros | Abrir Logros | Insignias obtenidas y por obtener con su avance | ✓ | [logros](pruebas_funcionales/windows_logros.png) |
| F10 | Perfil | Abrir el perfil | Nombre, país, región y opciones de seguridad y privacidad | ✓ | [perfil](pruebas_funcionales/windows_perfil.png) (correo oculto en la captura) |
| F11 | Diseño de escritorio | Ventana completa | Navegación lateral y contenido a dos columnas | ✓ | todas |

## Hallazgos

| Hallazgo | Qué se hizo |
|---|---|
| Al compilar faltaba el componente **ATL** de Visual Studio Build Tools (lo usan `flutter_local_notifications` y `flutter_secure_storage`) | Se instaló "C++ ATL for latest v143 build tools (x86 & x64)". Queda anotado para quien compile después |
| **Smart App Control** bloquea `kaizen.exe` y sus `.dll` porque no están firmados con un certificado comercial (error `0xc0e90002`) | En equipos con Smart App Control activo hay que desactivarlo para usar la app. Firmar el ejecutable requiere un certificado de pago; queda como mejora |
