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

Se generará un APK profile interno mediante tool/tt06_build.dart, con el Client ID público local, HTTPS y la firma ya registrada. El manifiesto conservará commit limpio, versión y SHA-256. Pendiente instalarlo sin borrar datos y comprobar cancelación en Xiaomi, mensaje, evento cancelado/version/canal y aislamiento de laboratorio. Los resultados del APK anterior no acreditan esta corrección física todavía.

Pendientes independientes: el proveedor de IA rechaza actualmente el acceso del worker (ACCESO_IA), la CI TT-04 del último head devuelve 401 con su secreto de lectura y las revisiones humanas no se atribuyen. No se publican credenciales, enlaces firmados ni imágenes originales de cámara.
