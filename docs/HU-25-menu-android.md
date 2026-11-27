# HU-25: auditoría al volver del menú de Android

Tarea: [HU-25](https://app.clickup.com/t/86bchrrc1), especialmente HU-25.05. Base: main. Sólo móvil; sin migraciones, cambios de permisos ni cambios del backend.

## Problema y cambio

En el Xiaomi con el APK d31c620, cerrar el selector nativo podía mostrar «No se pudo registrar el resultado del menú». El servidor recibía preparado/menu_abierto pero no el resultado. Al volver de Android, la validación de sesión suspendía la API; el registro se creaba antes de terminar esa validación y la guarda local lo rechazaba, sin llegar a Laravel.

ReportSharing espera ahora la revalidación de sesión antes de construir la petición de auditoría. Comprueba cuenta y laboratorio antes y después, conserva la invalidación A-B-A y registra el resultado del mismo intento una sola vez. No vuelve a abrir el menú. Una sesión revocada impide registrar el resultado; elegir un canal sigue significando sin_confirmacion, nunca entrega al destinatario.

## Validación del 27/11/2026

- Línea base: 23 pruebas de reportes/compartición correctas sobre main 07b6cea.
- Antes del cambio: cuatro regresiones nuevas fallaron y las nueve pruebas anteriores de compartición pasaron. Reproducen cancelado, sin_confirmacion y no_disponible durante una validación pendiente, y una sesión revocada al volver.
- Después: 27 pruebas de reportes/compartición correctas; suite móvil completa 209 correctas y 11 integraciones optativas omitidas.
- Análisis de los dos archivos modificados sin incidencias; formato y diff --check correctos.

Comandos: flutter pub get --enforce-lockfile; flutter test --no-pub --reporter expanded test/hu25_reports_test.dart test/hu25_sharing_test.dart; flutter test --no-pub --reporter expanded; flutter analyze --no-pub lib/services/report_sharing.dart test/hu25_sharing_test.dart; dart format sobre esos dos archivos. Los logs completos permanecen ignorados en build/evidence/HU-25-menu.

## Candidata física

APK profile interno generado con tool/tt06_build.dart desde b695421e3d23235125d3e84f633783b1aac6be2f, commit limpio: 1.0.0-tt06.b695421+1, 117672502 bytes, SHA-256 0cb3f7546264a11f87fef47c98d375c142dbf12f3b505b276969c0af0c6009df. Conserva HTTPS, Client ID público local y certificado registrado. Se verificó también la copia de la entrega en el checkout original. El manifiesto registra el estado al compilar; la aceptación posterior está en acceptance.json.

La actualización inicial falló por espacio insuficiente (653 MB libres). El titular liberó espacio y adb install -r terminó en Success, sin desinstalar ni borrar datos. dumpsys confirmó la versión b695421 instalada. El titular entró con Google, abrió la versión 2 ficticia con 45.5 y canceló el selector real: apareció el aviso correcto y la web registró cancelado / versión 2 / sistema a las 02:43 -06:00.

La versión 2 se liberó por el flujo web normal, después de autorización expresa del titular para la corrección ficticia manual. Su enlace móvil devolvió PDF 200, no-store/private y SHA-256 5ae9dfbee7d524a65efa5ba2c4f0128979b3a9089dcb7a6d5904e3c114a57c2c. Tras logout devolvió 410 cuando faltaban 162 segundos para vencer. Se reinició la app sin recuperar sesión/visor; el titular inició sesión de nuevo, comprobó que B no mostraba los datos A y volvió a A. La versión 1 conservó 43.5, identidad y huella originales, revisados en la captura del APK corregido.

Evidencia: [manifiesto, aceptación y hashes](evidence/hu25-menu-2026-11-27/). Las 209 pruebas automáticas y el check de CI del commit b695421 pasaron. No se seleccionaron destinatarios ni se afirmó entrega. La inspección privada del APK debug anterior se conserva separada: no se accedió a directorios privados de este APK profile. La fuente usa bytes en memoria, claves de documento por acceso/versión y cobertura automática de invalidación. La descarga web de la versión 2 se interrumpió; su archivo verificado procede del enlace móvil y se contrastó con versión/identidad/valor de la web, sin afirmar una segunda comparación literal de bytes web.

Las comprobaciones funcionales en el dispositivo pasaron. La revisión humana y la integración a main siguen pendientes y no se consideran aprobadas por esta evidencia.

Pendientes independientes: el proveedor de IA rechaza actualmente el acceso del worker (ACCESO_IA), la CI TT-04 del último head devuelve 401 con su secreto de lectura y las revisiones humanas no se atribuyen. No se publican credenciales, enlaces firmados ni imágenes originales de cámara.
