# Diseño integral de LIDIA móvil

Entrega del 30 de noviembre de 2026 sobre `main` `42916e3`. Incluye la Agenda de HU-36, personal del dueño HU-43, lector por foto TT-07 y los cambios recientes de reportes y aislamiento de sesiones.

## Alcance visual

Se conserva la paleta verde petróleo `#0F766E`, azul oscuro `#172033` y fondo `#F4F7F9`, además de los colores semánticos existentes de estados clínicos. El tema unifica tipografía, campos, botones, navegación, tarjetas, diálogos, menús y avisos.

| Vistas | Diseño aplicado |
| --- | --- |
| Login y recuperación | Marca LIDIA, entrada finita con movimiento reducido, panel de acceso y regreso a login siempre disponible. |
| Selección de laboratorio | Encabezado contextual y tarjetas de laboratorio. |
| Pacientes y expediente | Directorio con iniciales, búsqueda, ficha clínica y secciones de órdenes. |
| Órdenes y detalle | Filtros desplazables, tarjetas con estado, paginación adaptable y secciones de paciente, estudios, recipientes y acciones. |
| Muestra y lector | Identificación visual de la muestra, información agrupada e ingreso manual. Se conserva el botón de foto y la confirmación de identidad. |
| Captura manual | Estudios dentro de paneles y campos con identidad estable para conservar el foco al escribir. |
| Captura por IA | Preparación de imagen, identidad, propuestas y revisión humana dentro del mismo sistema visual. |
| Narración | Encabezado clínico, entrada y panel de revisión de hallazgos. |
| Versiones y PDF | Historial, contexto de versión y estados de acceso al visor; el contenido clínico del PDF se conserva. |
| Perfil y navegación | Identidad, firma, cambio de laboratorio y sesión organizados; se mantienen Agenda y avisos. |
| Administración y personal | Contexto del dueño, miembros, invitaciones y formularios de acceso adaptables. |
| Android | Icono oficial LIDIA, icono adaptativo y pantalla inicial. La variante de depuración se identifica como LIDIA QA. |

## Validación

- `flutter test --no-pub`: **300 correctas / 11 opcionales de backend real omitidas**.
- La matriz visual ejecuta 36 recorridos: 18 vistas/estados en 390 × 844 y en 320 × 568 con texto ampliado al 160 %. Recorre contenido desplazable y cancela la invitación sin enviar correo ni modificar datos clínicos.
- Se conserva y pasa la regresión TT-07 que comprueba el foco al escribir varios dígitos y el guardado posterior.
- `flutter analyze --no-pub --no-fatal-infos lib test integration_test test_driver tool`: sin errores ni advertencias. Permanece un aviso informativo previo de `localeId` en el servicio de dictado.
- Dependencias restauradas con `--offline --enforce-lockfile`, sin cambiar versiones.

## Transiciones y textos de la interfaz

Las secciones, encabezados, fichas, avisos y estados vacíos tienen entradas suaves de 850 ms con fundido y desplazamiento. Al cambiar entre Pacientes, Órdenes, Perfil y Agenda aparece «Cargando [sección]…» durante 2 segundos antes de la entrada del contenido. El cambio conserva el `IndexedStack`, las búsquedas y los formularios; Agenda puede consultar sus datos durante la espera. Las rutas conservan su transición compartida y los diálogos las transiciones de Material. Las animaciones terminan, se liberan al cerrar la vista y se omiten con movimiento reducido. En ese modo se mantiene la espera y se utiliza un reloj de arena estático. Nunca se conserva una copia visible del laboratorio anterior durante una transición.

Cuatro pruebas adicionales comprueban el final de la animación, conservación del foco y texto, movimiento reducido, eliminación inmediata del contenido anterior y cierre durante la entrada.

Seis pruebas de navegación comprueban la espera de 2 segundos, conservación de búsquedas, selección rápida de la última pestaña, cancelación al cambiar laboratorio, cierre de pantalla y regreso a la sección original. El temporizador se cancela también al cambiar la sesión o su versión de navegación; no se ejecuta una navegación atrasada sobre otro contexto.

Se retiraron las leyendas de piloto de la interfaz de IA. La confirmación se expresa como ausencia de datos de personas reales e identificadores visibles; conserva el requisito vigente del servidor. Los nombres y la identificación de los registros de prueba recibidos del backend se conservan, al igual que el contrato de procesamiento de IA.

## Integración y distribución

La rama parte del `main` actualizado. Los cruces de presentación se resolvieron localmente, conservando las funciones de Agenda, las restricciones clínicas actuales, el lector por foto y la integración de reportes. No contiene cambios del backend ni migraciones.

La APK para mostrar el diseño usa el paquete separado `com.lidia.labflow_mobile.hu25qa` y `config/railway.json` de producción, para utilizar las cuentas existentes del servidor. La firma QA no sustituye a la firma original de publicación, que conserva Freddy. Instalar esta variante no publica un backend ni distribuye una actualización de la app normal.

Las capturas locales se pueden generar desde `workspace_layout_test.dart` con `WORKSPACE_PREVIEW_DIR`, `WORKSPACE_PREVIEW_FONT` y `WORKSPACE_ICON_FONT`. Se usan exclusivamente datos ficticios. La validación real de correo, Google y de las funciones pendientes de HU-43 conserva su alcance independiente del diseño.
