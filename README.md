# LabFlow móvil

Cliente Flutter para la API v1 de LIDIA/LabFlow. TT-03.05 permite iniciar sesión, elegir un laboratorio autorizado, consultar pacientes y sus órdenes, cambiar de laboratorio y revocar la sesión.

Tarea: https://app.clickup.com/t/86bchxk98

## Ejecutar

Se validó con Flutter 3.47.4 y Dart 3.13.3. Instala las dependencias del archivo de bloqueo y configura Android SDK.

```sh
flutter pub get
flutter run --dart-define=API_BASE_URL=https://labflow-saas-production.up.railway.app/api/v1
```

La URL predeterminada corresponde al despliegue proporcionado por el equipo. Se exige HTTPS salvo desarrollo local autorizado. No incluyas contraseñas ni tokens en el código o en `--dart-define`: se introducen en la pantalla de acceso y el token se conserva con `flutter_secure_storage`.

La API recibe `correo`, `password` y `dispositivo`; devuelve la cuenta y sus laboratorios. La selección de laboratorio rota el token. Cambiar de laboratorio o cerrar sesión elimina las pantallas clínicas anteriores. Si falla la red al cerrar sesión, la app elimina el acceso local y avisa que no se pudo confirmar la revocación en el servidor.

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

## HU-05: acceso, laboratorio y cierre de sesión

La rama `fix/HU-05` integra las cinco subtareas en la app actual de la raíz,
partiendo de `3d52966` (TT-03.05). Las ramas anteriores de HU-05 se conservan
localmente como respaldo; no se vuelve a añadir la aplicación antigua de
`labflow_mobile/` ni se reemplazan los módulos clínicos del equipo.

- HU-05.01: cliente común por HTTPS, origen o prefijo `/api/v1`, sin reenviar
  credenciales por redirecciones ni a servidores ajenos.
- HU-05.02: correo y contraseña exacta, espera sin envíos duplicados y mensajes
  seguros ante credenciales incorrectas, validación y fallos de red.
- HU-05.03: token en almacenamiento seguro por servidor y entorno. Reapertura
  validada mediante `GET auth/me` antes de mostrar identidad.
- HU-05.04: membresías autorizadas, token rotado y laboratorio activo visible
  incluso en rutas de pacientes. Cambiar el contexto descarta respuestas previas.
- HU-05.05: cierre con revocación y borrado local; vencimiento por temporizador,
  reanudación o 401. Un fallo al borrar bloquea acceso hasta reintentar la limpieza.
  Sin conexión se cierra localmente y se informa que la revocación no se confirmó.

El nuevo espacio de almacenamiento evita reutilizar tokens de otro entorno.
Después de actualizar desde la versión anterior se solicita iniciar sesión.
No se requiere una migración de esquema ni modificar la base de desarrollo.

Para desarrollo local con un servidor desechable, HTTP necesita autorización
explícita en debug; las compilaciones profile/release exigen HTTPS:

```powershell
flutter run --dart-define=API_ENVIRONMENT=development --dart-define=API_ALLOW_LOCAL_HTTP=true --dart-define=API_BASE_URL=http://127.0.0.1:18053/api/v1
flutter test --no-pub
flutter analyze --no-fatal-infos lib test integration_test test_driver tool
```

Las pruebas Android locales `integration_test/hu05_test.dart` requieren
`LOGIN_DISPOSABLE_DATABASE=true` y el servidor de fixtures en
`http://127.0.0.1:18053/api/v1`. `tool/hu05_session_probe.dart` comprueba
persistencia entre dos procesos del mismo APK instalado una sola vez. Está
bloqueada fuera de debug y de esa API local. No usar fixtures en Railway.

La prueba `integration_test/hu05_https_test.dart`, habilitada con
`RUN_REMOTE_CONNECTION_CHECK=true`, comprueba únicamente HTTPS y el 401
`NO_AUTENTICADO` sin iniciar sesión. Se detiene si encuentra un token previo.
La aceptación autenticada completa sobre la nueva rama se mantiene en la historia
HU-05 para revisión. Evidencia de integración: `docs/evidence/HU-05-integracion.json`.

Tareas: [HU-05](https://app.clickup.com/t/86bchrq62),
[HU-05.01](https://app.clickup.com/t/86bchxk15),
[HU-05.02](https://app.clickup.com/t/86bchxk16),
[HU-05.03](https://app.clickup.com/t/86bchxk1b),
[HU-05.04](https://app.clickup.com/t/86bchxk1d) y
[HU-05.05](https://app.clickup.com/t/86bchxk1c).

## HU-06: Google y recuperación de acceso

El botón **Continuar con Google** solicita una identidad mediante el SDK Android.
El intercambio con Laravel de HU-06.02 crea la sesión LIDIA usando los permisos
del backend y conserva el acceso por contraseña. Detalle y validación local en
[HU-06](docs/HU-06.md). Configurar el Client ID web,
registrar la firma Android y comprobar el APK físico según la
[guía de HU-06.01](docs/HU-06.01-google-android.md).

**Olvidé mi contraseña** envía la solicitud a la API y orienta a completar el
cambio en el navegador. Al regresar, la app revalida su sesión con Laravel:
oculta el contenido mientras comprueba, retira accesos revocados y conserva la
pantalla abierta si los permisos siguen válidos. Los errores permiten reintentar
sin mostrar datos de otra sesión ni diagnósticos privados.
