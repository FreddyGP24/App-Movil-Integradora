# HU-25 — Prueba en Xiaomi y preparación de staging

Fecha: 22/11/2026, America/Mexico_City. Tarea: [HU-25](https://app.clickup.com/t/86bchrrc1).

**Aceptación física de nube parcial. El bloqueo inicial se superó el 22/11: versión 1, visor, menú y vencimiento real comprobados.** El relato inicial se conserva como historial; los resultados posteriores están al final.

Se conserva separada la aceptación local física del 22 de octubre. No se atribuyen sus resultados de PDF, vencimiento o caché al staging actual ni al Xiaomi.

## Versiones y pruebas realizadas

- Xiaomi 2201116PG, Android 13; app habitual `com.lidia.labflow_mobile`, versión `1.0.0-tt06.d31c620+1`, APK fuente `d31c620b8e6dcdffe91c9938d69737fe4743c56c`. Su huella y la instalación se verificaron durante la preparación de TT-04 del mismo día; aquí se reconfirmó la versión instalada.
- Backend publicado `23d228fb693560fcd7d45ae5d88c034a6de3252c`, despliegue web `1618b583-c534-4d12-85b4-631da3667946`, confirmado en Railway. No se despliega código como parte de esta prueba.
- Pruebas existentes ejecutadas desde `ff4638bf5963e914de4ee437227924444c0c3498`: `flutter test --no-pub --reporter expanded test/hu25_reports_test.dart test/hu25_sharing_test.dart`. **23 correctas, 0 fallos**. Cubren reglas de estados, visor, invalidación por cambio de laboratorio, renovación y compartición con dobles; no acreditan un PDF de staging.
- La app del Xiaomi mostró ORD-000001 del laboratorio A en **Borrador**, sin versiones PDF liberadas. El titular lo confirmó y se revisó la captura `borrador-orden-a.png`, que sólo contiene datos ficticios.
- La web conservaba el borrador `42.5 u/demo`, paciente ficticio A y muestra recibida. Al intentar liberar con modalidad autógrafa, la validación existente exigió completar datos del perfil sanitario, domicilio y responsable. El domicilio ficticio del paciente sí está registrado y la cédula del responsable estaba vacía; no se atribuye ausencia de todos los campos a un mensaje de validación conjunto. La existencia del perfil del laboratorio A no se inspeccionó con permisos de administrador. No se creó una versión.

## Preparación alternativa en el laboratorio B

La cuenta utilizada tiene rol QUÍMICO en A y DUEÑO en B. Como el titular no dispone de una cuenta administradora de A, se preparó la alternativa B usando sus permisos existentes, sin modificar roles:

1. Perfil del laboratorio con razón social, domicilio y responsable claramente ficticios. Cédula y referencia de aviso: `QA-HU25-SIN-VALIDEZ`; título: `FICTICIO - sin validez profesional`.
2. Perfil del responsable: el titular revisó y guardó directamente en la web un marcador de software con el texto **PRUEBA HU-25 - SIN VALIDEZ / NO ES FIRMA - SOLO DATOS FICTICIOS**. No se utilizó una firma o cédula real. La declaración personal del formulario la confirmó el titular.
3. Estudio **QA-HU25-20261122 / PRUEBA FICTICIA HU-25 - SIN USO CLINICO**, ID `01a2046f-4dd5-73bb-bf39-15d4b32c8447`.
4. Parámetro numérico obligatorio **Parametro ficticio HU-25**, unidad `u/demo`, método de software ficticio y referencia ficticia 0–100. Requisito: muestra de software, recipiente vacío, sin aditivo, volumen no aplicable y sin recolección biológica.

El editor confirmó **Datos completos para revisión final**. El estudio se conserva en borrador: muestra **La aprobación requiere un químico del laboratorio** y no ofrece la acción de aprobar al DUEÑO. No se creó una orden B, no se tomaron/recibieron muestras B ni se liberaron resultados B.

El titular inicialmente indicó disponer de una cuenta QUÍMICO de B, pero al intentar el acceso aclaró que **no tiene sus datos de acceso**. No se introdujeron credenciales por el agente ni se enviaron recuperaciones o invitaciones. La web quedó en Acceso para continuar cuando esté disponible esa cuenta.

## Punto de continuación del intento inicial

Con una cuenta de pruebas QUÍMICO de B: abrir el estudio preparado, revisar y activar su definición. Después crear una orden para el paciente ficticio B y preparar el reporte con datos de software. Alternativamente, un administrador de A puede completar los datos de prueba que correspondan para retomar ORD-000001.

Siguen pendientes en esta ejecución de staging: versiones liberadas/en generación, visor PDF y comparación con web, selector de compartir, cancelación/auditoría, vencimiento real, renovación, revocación al salir y aislamiento/caché. No se envió un reporte a ningún destinatario. Las revisiones de Sergio (contenido/versiones), Brayan (canal/auditoría) y la integración backend hacia main no se atribuyen.

El intento inicial no cambió producto, migraciones, despliegues ni accesos. Las capturas web que incluyen el correo de la cuenta y los logs completos permanecen ignorados; esta entrega no publica credenciales, enlaces firmados, serial ni firmas reales. Los estados históricos de ClickUp se conservan; la aceptación publicada sigue siendo parcial.

## Continuación comprobada — 22/11/2026

El titular autorizó publicar y ejecutar la herramienta limitada de preparación ficticia en el backend, PR #33. Dry-run y apply completaron el perfil A ausente y la cédula ficticia vacía. Se conservó el runtime 23d228f y se restauró el pre-deploy original tras comprobar la salud del servicio. No se cambiaron roles, cuentas, secretos, firmas, esquema ni resultados mediante esa herramienta. La alternativa B no se activó ni necesita credenciales nuevas para continuar A.

En el Xiaomi, el borrador guardó 43.5 u/demo, revisión 2, a las 12:59:26. La web confirmó el mismo valor. El flujo web normal liberó la versión 1 a las 13:01:31 -06:00, con modalidad autógrafa pendiente en el reporte impreso y todos los datos claramente ficticios. El worker generó el PDF; el titular abrió esa versión en el visor nativo y confirmó 43.5. Se inspeccionaron la captura nativa y el PDF web renderizado mediante Poppler. Mismo paciente, orden, versión, contenido y huella. Archivos: pdf-version1-xiaomi.png y pdf-version1-web.png.

Versión: 01a204a2-8d36-72db-9b18-9e527adce539. Huella del contenido: ba4f7bd3f806b49b750e6df53eac68bc5c4debd4e7e2c9585833d4b51e01caa0. SHA-256 de los bytes web: 8cdc035a320877fc2f340d8a3ee82195bf4fb5603ed52f01f5697f34bbe36f1c.

El menú real de Xiaomi se abrió desde el visor (menu-version1.png). El titular eligió Chrome para consultar sólo el reporte ficticio; no se eligieron contactos ni se envió a un destinatario. El enlace móvil por HTTPS respondió 200 con application/pdf, Cache-Control no-store/private y bytes del mismo SHA-256. Vencía a las 19:14:59 UTC. La consulta de las 19:15:01 UTC devolvió 410 sin PDF, tras el vencimiento real, sin cambiar reloj ni cancelar antes. La auditoría web mostró preparado, menu_abierto, enlace_abierto y sin_confirmacion con versión 1 y canal sistema. No se atribuye recepción al paciente. Los enlaces firmados y la jerarquía de Chrome permanecen sólo en archivos locales ignorados.

Quedan para la continuación: cancelación auditada del selector, nuevo enlace válido tras vencer y revocación anticipada al cerrar sesión, aislamiento visible A-B-A y comprobaciones de caché admisibles en este APK profile. No se atribuye al Xiaomi la inspección privada realizada en la variante debug del realme en octubre. Versiones adicionales y las revisiones de Sergio/Brayan e integración backend siguen separadas de estos resultados.

## Reanudación — 27/11/2026

Railway conserva 23d228f, servicio web SUCCESS y pre-deploy vacío, sin cambios staged. El Xiaomi conserva el APK TT-06 d31c620. La app habitual rechazó correctamente su sesión anterior y pidió iniciar sesión de nuevo; el titular entró con Google en A. Una pantalla de acceso previa pertenecía a TT-04 QA, variante independiente usada con correo/contraseña. No se acredita un fallo de Google en el APK TT-06 por ese intento en otra variante.

ORD-000001 ya está completada; la app oculta por diseño la captura ordinaria y el backend exige un flujo de nueva versión después de una liberación. Se continúa la foto/IA de TT-06 con ORD-000002, previamente preparada con muestra recibida, sin reabrir ni alterar la orden liberada.
