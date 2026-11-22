# TT-04 — Intento físico en Xiaomi, 22/11/2026

Tarea: [TT-04](https://app.clickup.com/t/86bchrre6). Resultado: **bloqueado antes de ejecutar el smoke; no aceptado**.

La consulta de Railway confirmó `23d228fb693560fcd7d45ae5d88c034a6de3252c` en el servicio web de `lidia-staging`, despliegue `1618b583-c534-4d12-85b4-631da3667946`. Los cinco servicios aparecen disponibles, sin fallos recientes ni cambios pendientes. HTTPS `/up` respondió 200 y `/api/v1/auth/me` sin credenciales respondió 401.

Dispositivo: Xiaomi 2201116PG, Android 13, autorizado por USB. Se verificó el hash del APK TT-06 `d31c620`, se instaló sin reemplazar una app existente y el titular inició sesión directamente en el teléfono. La pantalla mostró el laboratorio ficticio A. No se registró el método de login ni se atribuye una nueva aceptación de Google. Android rechazó los toques ADB; no se cambiaron ajustes de seguridad.

Se conservó la rama anterior y sus cambios de IDE, y se utilizó la rama existente `feature/TT-04-integracion-continua`, commit móvil `6468663fc9690d1710d4a1446b40e25b07450ed9`, emparejado con la candidata publicada. El APK de la prueba se compiló correctamente con Flutter 3.47.4 / Dart 3.13.3, paquete `com.lidia.labflow_mobile.tt04qa`, versión `1.0.0-tt04qa`. SHA-256: `a15b1d56d3d88d480b7b1a509e793de2a3464252e2f03b720a7af4b0255c93e7`.

La instalación de QA recibió `INSTALL_FAILED_USER_RESTRICTED: Install canceled by user` en los tres intentos automáticos de Flutter y un intento posterior de ADB. `flutter drive` terminó con salida 1 **sin ejecutar el test**. El resultado del dispositivo del 22 de octubre no se reutilizó. A/B propio 200, ajeno 404 y repetición del token revocado 401 siguen pendientes de esta ejecución sobre la candidata publicada. La app normal y su sesión se conservaron.

Las regresiones existentes ejecutadas por separado pasaron: **3 pruebas, 0 fallos**. Comprueban que no se acepta un resultado vacío/parcial ni revocación fallida y que Flutter consume el contrato real exportado de Laravel.

Comandos (el identificador privado del dispositivo se sustituye por `DEVICE`):

```text
flutter drive --driver=test_driver/tt04_driver.dart --target=integration_test/tt04_staging_test.dart -d DEVICE --android-project-arg=tt04Acceptance=true --dart-define-from-file=config/railway.json --no-pub
flutter test --no-pub --reporter expanded test/tt04_result_test.dart test/backend_contract_test.dart
adb -s DEVICE install -r build/app/outputs/flutter-apk/app-debug.apk
```

La CI previa de la pareja exacta continúa documentada en el [intento 3 aprobado](https://github.com/FreddyGP24/App-Movil-Integradora/actions/runs/39919083665/attempts/3). No se ejecutó una CI nueva como parte de esta prueba local. El [PR móvil #10](https://github.com/FreddyGP24/App-Movil-Integradora/pull/10) y el [PR backend #36](https://github.com/BrayanLopezY/labflow-saas/pull/36) conservan su entrega independiente. La consulta actual de revisiones del PR backend no devolvió aprobaciones.

Evidencia sanitizada: `result.json` y `https-checks.json`. El APK QA se conserva localmente bajo `build/deliveries/TT-04/2026-11-22-6468663/`. Logs completos, capturas sin filtrar, credenciales y serial del teléfono no se publican. No se agregan migraciones ni cambios del producto. TT-04 permanece en curso; falta aceptar la instalación QA, ejecutar el smoke y acreditar la revisión de Luis Miguel. Las aceptaciones específicas de cámara, IA y PDF no se infieren de este intento.
