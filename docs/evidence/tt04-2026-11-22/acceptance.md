# TT-04 — Smoke físico aprobado en Xiaomi

Fecha: 22/11/2026, America/Mexico_City. Tarea: [TT-04](https://app.clickup.com/t/86bchrre6).

**Resultado final: accepted=true; flutter drive terminó con salida 0.** La prueba del dispositivo concluyó a las 11:46 locales. Sustituye el bloqueo de instalación del intento previo; no reutiliza el resultado del 22 de octubre.

## Versión comprobada

- Backend publicado: `23d228fb693560fcd7d45ae5d88c034a6de3252c`, rama `test/TT-04-candidata-HU-15-HU-25`, Railway `lidia-staging`, despliegue web `1618b583-c534-4d12-85b4-631da3667946`. Confirmado antes y después del smoke; sin despliegues nuevos.
- Fuente del APK/test móvil: `6468663fc9690d1710d4a1446b40e25b07450ed9`. La revisión documental `a0a964d` no cambia `lib`, `integration_test`, `test_driver`, `tool`, `android` ni los locks respecto de esa fuente.
- Dispositivo: Xiaomi 2201116PG, Android 13, autorizado por USB. APK QA `com.lidia.labflow_mobile.tt04qa`, versión `1.0.0-tt04qa`, 167481357 bytes; Flutter 3.47.4 / Dart 3.13.3.
- SHA-256 del APK: `a15b1d56d3d88d480b7b1a509e793de2a3464252e2f03b720a7af4b0255c93e7`. Se comprobó tanto el archivo local como el `base.apk` instalado.

## Resultado observado

| Comprobación | Resultado |
| --- | --- |
| Acceso con correo y contraseña ficticios introducidos por el titular | Correcto |
| Paciente propio A / intento con paciente B | HTTP 200 / HTTP 404 |
| Paciente propio B / intento con paciente A | HTTP 200 / HTTP 404 |
| Navegación nativa a cada expediente | Correcta; A muestra sus órdenes, B sin órdenes |
| Cierre de sesión QA y eliminación de su token en almacenamiento seguro | Correctos |
| Reutilización del token cerrado en `/api/v1/auth/me` | HTTP 401, NO_AUTENTICADO |
| Validador estricto del driver | accepted=true |
| HTTPS `/up` y API sin sesión (comprobación previa del mismo día) | 200 / 401 |
| Regresiones existentes de contrato y validador (misma fuente, antes del smoke) | 3 correctas, 0 fallos |

## Instalación y ejecución

El intento previo de Flutter y las repeticiones USB recibieron `INSTALL_FAILED_USER_RESTRICTED: Install canceled by user`; el titular confirmó que no aparecía un aviso. Fueron cinco instalaciones USB rechazadas antes de resolverlo. Se conservan el resultado inicial en `attempt-usb.json` y el historial Git de `a0a964d`.

Se copió el APK verificado a Descargas y el titular lo instaló mediante el instalador normal de Android. No se desactivaron protecciones ni se cambiaron ajustes de seguridad. Después se inició el mismo APK de integración y el driver se conectó con `--use-existing-app` al servicio Flutter local, mediante un puerto ADB temporal. La prueba utiliza sus acciones de widgets existentes; no necesita los toques ADB que el Xiaomi había rechazado. Se retiró el puerto temporal al terminar. QA quedó instalada y con sesión cerrada; la app normal y su sesión se conservan por ser otro paquete.

Comandos registrados (identificador del dispositivo y endpoint privado sustituidos por marcadores):

```text
flutter drive --driver=test_driver/tt04_driver.dart --target=integration_test/tt04_staging_test.dart -d DEVICE --android-project-arg=tt04Acceptance=true --dart-define-from-file=config/railway.json --no-pub
flutter test --no-pub --reporter expanded test/tt04_result_test.dart test/backend_contract_test.dart
adb -s DEVICE push APK_VERIFICADO /sdcard/Download/LabFlow-TT04-QA-6468663-20261122.apk
# El titular instala el archivo en el teléfono; se inicia QA y se prepara un forward local.
flutter drive --driver=test_driver/tt04_driver.dart --target=integration_test/tt04_staging_test.dart -d DEVICE --use-existing-app=LOCAL_VM_SERVICE_URI --no-pub
```

## Evidencia y alcance

`android-result.json` es la respuesta nueva del driver; `result.json` vincula fuente, APK, despliegue y resultados. Se revisaron visualmente las tres capturas: contienen sólo expedientes ficticios A/B y el formulario con sesión cerrada, sin credenciales. `SHA256SUMS.txt` permite comprobar los archivos publicados. Los logs completos y el endpoint de depuración permanecen ignorados; no se publica serial, contraseña ni token.

La [CI aprobada de la pareja 6468663 / 23d228f](https://github.com/FreddyGP24/App-Movil-Integradora/actions/runs/39919083665/attempts/3) se complementa ahora con el smoke de nube y dispositivo sobre esa candidata publicada. El push de esta documentación no se presenta como una CI nueva ya verificada. El [PR móvil #10](https://github.com/FreddyGP24/App-Movil-Integradora/pull/10) y el [PR backend #36](https://github.com/BrayanLopezY/labflow-saas/pull/36) conservan su integración pendiente hacia `main`.

Este smoke básico acredita acceso, aislamiento y revocación; no completa las aceptaciones específicas de cámara, captura, Google, SMTP, IA o PDF de otras historias. No se realizan migraciones ni cambios del producto. Hay evidencia para completar TT-04.04 y TT-04.05; la tarea principal mantiene pendiente la revisión de Luis Miguel y la integración de los PR. HU-26 continúa excluida.
