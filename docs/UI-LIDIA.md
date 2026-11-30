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
