# Estilos e identidad visual de LIDIA móvil

Solicitud directa del usuario: mejorar los estilos de toda la app, conservar los colores, animar el login e identificar la aplicación y su arranque con LIDIA.

## Alcance

Rama local `codex/app-estilos-lidia`, basada en HU-43 móvil `337f968`. HU-43 conserva su PR separado: https://github.com/FreddyGP24/App-Movil-Integradora/pull/19. No se mezclan estos cambios visuales en ese PR.

El tema compartido alcanza todas las pantallas: tipografía, encabezados, botones, campos, tarjetas, listas, navegación, diálogos, paneles y mensajes. Conserva el ColorScheme original, verde `#0F766E`, azul oscuro `#172033`, fondo `#F4F7F9` y los neutros existentes. Los colores semánticos de los estados clínicos no se modifican.

El login usa entrada gradual de marca, formulario y opciones, sin ciclos permanentes. Las pantallas cortas utilizan un encabezado compacto; con texto ampliado el formulario conserva desplazamiento. Las transiciones y la entrada respetan la opción de reducir animaciones. Se mantienen controladores, rutas, validación y contratos de autenticación.

## Icono y arranque Android

El monograma se reutiliza de `components/lidia-mark.blade.php` de la web; no se rediseña la marca. `assets/branding/lidia-icon.svg` conserva el vector con los colores de móvil. Se agregan iconos adaptativos, variante monocromática Android 13, iconos redondos y PNG para las cinco densidades. El manifiesto declara icon y roundIcon. El splash muestra LIDIA en Android 12+ y versiones anteriores, también con el sistema en modo oscuro, manteniendo el fondo claro de la app.

La aplicación normal conserva el nombre LIDIA LabFlow. La variante interna `--android-project-arg=hu25Acceptance=true` se identifica como **LIDIA QA**, paquete `com.lidia.labflow_mobile.hu25qa`. No es una firma de publicación en tiendas.

## Reproducción

Usar Flutter 3.47.4 y Dart 3.13.3; restaurar con `flutter pub get --offline --enforce-lockfile`. No se añaden dependencias ni fuentes remotas. Para regenerar PNG y vistas con datos ficticios:

```powershell
$env:STYLE_FONT_DIRECTORY='<Flutter SDK>/bin/cache/artifacts/material_fonts'
flutter test --no-pub tool/render_lidia_preview.dart
```

Las vistas se escriben en `build/style-previews/` y no contienen cuentas reales ni consultas a Railway. El SVG y el pintor usan el mismo trazado oficial de LIDIA.

Validación: `flutter test --no-pub --concurrency=1 --reporter expanded`, `flutter analyze --no-pub` y compilación APK QA contra preproducción. El aviso previo de localeId en narrative_screen no pertenece al cambio visual. La aceptación en teléfono y la publicación se registran por separado; no hay cambios del backend ni despliegue a producción por esta entrega.

## Resultado comprobado

Implementación visual: `8eb36e7`. Candidata local `8b13f13` combina estos estilos con HU-43 y TT-07 para conservar el lector por foto; la fusión terminó sin conflictos de archivos. La candidata pasó **237 pruebas**, con 11 comprobaciones opcionales de backend real omitidas. Las cuatro regresiones visuales verifican entrada finita, movimiento reducido, acceso con texto ampliado y estados vacíos en pantallas cortas. El análisis no introdujo incidencias nuevas.

El APK debug se compiló contra `https://labflow-saas-preproduction.up.railway.app/api/v1`, con entorno staging. Paquete `com.lidia.labflow_mobile.hu25qa`, nombre **LIDIA QA**, versión `1.0.0-lidia.estilos-hu25qa`. SHA-256 `312c625a69048fa07c4f3dbfd63abd3884549e1f84fb15a736654727fd98c750`; 212471149 bytes. La firma coincide con la APK QA anterior y se actualizó con `adb install -r`, sin desinstalar ni borrar datos.

En realme RMX5566 / Android 16 se comprobó la pantalla completa de acceso y el icono de LIDIA en Información de la aplicación. Se dejó LIDIA QA abierta en el login. No se inició sesión con cuentas reales ni se acredita aquí Google, correo o recorrido clínico autenticado. Las capturas locales están fuera de Git.

## Entrega para Freddy

Estilos: https://github.com/FreddyGP24/App-Movil-Integradora/pull/20, con revisión solicitada a FreddyGP24. Su base temporal es HU-43 móvil, PR 19; integrar esa dependencia primero y retargetear el PR visual a main. HU-43 backend conserva su PR 53 en BrayanLopezY/labflow-saas. La candidata combinada con TT-07 tiene su propia evidencia y no sustituye la revisión de cada PR.

El usuario encargó a Freddy la firma y publicación final. Para actualizar la aplicación normal usar el paquete `com.lidia.labflow_mobile`, el servidor HTTPS de producción y `API_ENVIRONMENT=production`, sin `--android-project-arg=hu25Acceptance=true`. Mantener la configuración pública de Google e incrementar versionCode. Firmar con la clave original: certificado SHA-1 `894b104de5c7c22a06a0bc7c83a0d147b23e746c`. La firma de la APK QA es distinta y no sirve para actualizar la app normal.

No desinstalar la app normal para resolver una firma incompatible. No versionar keystore, contraseñas, `.env` o configuración local de Google. Aplicar y comprobar el backend HU-43 y su migración antes de publicar una APK que exponga la administración del dueño. Las cuentas de producción y preproducción se administran por separado. Estos PR no constituyen un despliegue a producción ni el cierre completo de HU-43.
