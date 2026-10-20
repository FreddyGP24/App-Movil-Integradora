# LabFlow móvil

Cliente Flutter para la API v1 de LIDIA/LabFlow. TT-03.05 permite iniciar sesión, elegir un laboratorio autorizado, consultar pacientes y sus órdenes, cambiar de laboratorio y revocar la sesión.

Tarea: https://app.clickup.com/t/86bchxk98

## Ejecutar

Se validó con Flutter 3.47.4 y Dart 3.13.3. Instala las dependencias del archivo de bloqueo y configura Android SDK.

```sh
flutter pub get
flutter run --dart-define=API_BASE_URL=https://labflow-saas-production.up.railway.app/api/v1
```

La URL predeterminada apunta al staging del equipo. Fuera de la red local se exige HTTPS. No incluyas contraseñas ni tokens en el código o en `--dart-define`: se introducen en la pantalla de acceso y el token se conserva con `flutter_secure_storage`.

La API recibe `correo`, `password` y `dispositivo`; devuelve la cuenta y sus laboratorios. La selección de laboratorio rota el token. Cambiar de laboratorio o cerrar sesión elimina las pantallas clínicas anteriores. Si falla la red al cerrar sesión, la app conserva la sesión para permitir reintentar su revocación.

## Verificar

```sh
flutter test
flutter analyze --no-fatal-infos lib test integration_test test_driver
flutter build apk --debug --dart-define=API_BASE_URL=https://labflow-saas-production.up.railway.app/api/v1
```

La prueba física requiere un Android autorizado mediante USB y los dos pacientes ficticios de la evidencia TT-03, creados previamente desde la web:

```sh
flutter drive --driver=test_driver/staging_driver.dart --target=integration_test/staging_test.dart -d ID_ANDROID --dart-define=API_BASE_URL=https://labflow-saas-production.up.railway.app/api/v1 --no-pub
```

El titular introduce sus credenciales directamente en el teléfono cuando aparece el acceso. Después, la prueba consulta cada paciente en su laboratorio, exige 404 al intentar consultar el paciente del otro laboratorio, cierra sesión y exige 401 al reutilizar el token revocado. Guarda capturas y resultados sin credenciales en `build/evidence/tt03/`.

La cuenta de aceptación debe tener acceso a ambos laboratorios ficticios. Puedes prellenar su correo con `--dart-define=TT03_TEST_ACCOUNT=correo`; la contraseña siempre se escribe en el dispositivo. La prueba revoca primero cualquier sesión previa del teléfono.

La captura de resultados, narración y firma pertenecen a sus historias respectivas; este recorrido de aceptación verifica acceso y consulta. Los datos de la prueba son ficticios.
