# HU-15 — candidata y validación sin teléfono, 28/11/2026

Actualización posterior: el titular volvió a conectar el Xiaomi y se completó
el [recorrido físico de HU-15](xiaomi-acceptance.md). Este documento conserva
la situación de la continuación sin teléfono y la pasada Samsung parcial;
sus pendientes de dispositivo quedan sustituidos por esa evidencia nueva.

Historia: [HU-15](https://app.clickup.com/t/86bchrr67). Revisión: Luis Miguel.
La app móvil admite únicamente `QUIMICO` por laboratorio. Dueño y Recepción
conservan los permisos web existentes. No hace falta una cuenta física de
Recepción para aceptación positiva.

## Versiones verificadas

| Elemento | Identidad y resultado |
| --- | --- |
| Fuente API para revisión | [PR #28](https://github.com/BrayanLopezY/labflow-saas/pull/28), código `8e56e8b283d868ad36dcdf8553ad559426da2b20`, base main `5d1d5facb1b15854dfb34330c172246db8c4dcd7` incorporada por merge |
| Fuente móvil | [PR #17](https://github.com/FreddyGP24/App-Movil-Integradora/pull/17), `9cc6b693d53a59802a7efe66622235ebf6872d87` |
| APK conjunto | `caeb63439447950c29ebd6d8ad2037ffe051ec1b`: main móvil `e87718e`, HU-15 `9cc6b69` y arreglo HU-25 `c7850f0` |
| APK instalado | `com.lidia.labflow_mobile`, `1.0.0-tt06.caeb634+1`, profile para pruebas internas; actualización instalada correctamente en Samsung SM-S721B / Android 16 |
| SHA-256 APK | `84721e269e20924db10148fd976c08f6b4c3fcbd67f5397130864eaa41377f62`, 117672498 bytes |
| API durante instalación y carga de órdenes | `84d41526da830248ebc7091e156801f4f3401996`, despliegue Railway `9959d279-b5f9-438a-8cc9-27d91faa6143`, SUCCESS |

El nombre TT-06 del APK procede del constructor de distribución ya existente;
el commit y el hash identifican esta candidata HU-15. Los commits posteriores
que sólo añaden esta evidencia no son el código con el que se compiló el APK.
No se reescribe el manifiesto original, cuya aceptación física completa sigue
pendiente.

## Comprobaciones completadas sin dispositivo

- API para revisión: `php vendor/bin/phpunit --testsuite Unit,Feature` pasó en
  CI con **768 pruebas / 7926 aserciones**, tanto PHP 8.2 como PHP 8.3.
  [Ejecución 46126394421](https://github.com/BrayanLopezY/labflow-saas/actions/runs/46126394421).
- En esa ejecución, `php vendor/bin/phpunit -c phpunit.postgresql.xml` pasó con
  **115 pruebas / 683 aserciones**, PostgreSQL 18 desechable. Composer instaló
  las versiones de `composer.lock`. Newman: 72 aserciones sin fallos.
- [Contenedor 46126394422](https://github.com/BrayanLopezY/labflow-saas/actions/runs/46126394422):
  construcción desde locks, migraciones sólo en CI, arranque con rol limitado,
  salud, login, assets y rechazo de credenciales administrativas correctos.
- La base de runtime de staging es distinta de main: la candidata API
  `84d4152` pasó localmente **622 pruebas / 6367 aserciones**; CI PHP 8.2/8.3 y
  PostgreSQL pasó en [46125671002](https://github.com/BrayanLopezY/labflow-saas/actions/runs/46125671002),
  y el contenedor en [46125671009](https://github.com/BrayanLopezY/labflow-saas/actions/runs/46125671009).
  Los recuentos diferentes no se atribuyen a una misma base.
- APK conjunto: `flutter test --no-pub --reporter expanded`, **220 correctas /
  11 optativas omitidas**. La aceptación HTTP optativa `test/hu15_backend_test.dart`
  se activó aparte contra Laravel real `84d4152` en `127.0.0.1:18065`, SQLite nueva
  y datos ficticios: correcta. Químico consulta lista/detalle/muestra y captura
  autorizada; la orden ajena devuelve 404; Dueño/Recepción no obtienen token.
  Servidor y marcador temporal retirados. Sin `.env` ni base compartida.
- Análisis final de los **11 archivos Dart modificados** entre `e87718e` y
  `caeb634`, mediante `flutter analyze --no-pub <archivos>`: **sin incidencias**.
- Las regresiones cubren filtros por folio/paciente/estado, carga/vacío/error y
  reintento, dos recipientes con sus identidades, respuestas tardías, roles mixtos,
  selección forzada, tokens anteriores y pérdida de rol. Contraseña y Google en
  web siguen admitiendo Dueño, Químico y Recepción según sus permisos existentes.
- Se añadió una regresión del enlace móvil firmado: al perder Químico devuelve
  403 aunque el nuevo Dueño todavía pueda abrir el mismo PDF por web. Antes del
  arreglo devolvía 200. El arreglo sólo cambia la política del enlace móvil;
  `ApiReportTest` pasó con 8 pruebas / 79 aserciones en la candidata de runtime.

## Staging observado después

El equipo publicó posteriormente `b9518fd26186bac54167da9280143af4bf93e7bc`, rama
`test/HU-38-HU-30-candidate`, despliegue `4faf00ad-6f8e-4ad2-b6c6-8c1b353474dc`
SUCCESS. No quedan cambios preparados. Se conservó ese despliegue.

Los blobs de `MobileLaboratoryAccess`, `MobileReportSharing`, `ApiIdentityController`,
`ApiOrderController`, `AuthenticateAccessToken` y `ApiLaboratoryContext` coinciden
exactamente con el código revisado `8e56e8b`. `GoogleAuthController` difiere por
la integración web de otras historias; su método móvil `exchange` conserva
`MobileLaboratoryAccess::context` antes de emitir el token. Esto verifica la
presencia del código, no sustituye una prueba autenticada del runtime nuevo.

La [comprobación pública de salud](cloud-smoke.json) pasó: `/up`, `/login` y
`/saas/login` devuelven 200; `/api/v1/auth/me` y `/api/v1/ordenes` devuelven 401 sin
credenciales. No se desplegó de nuevo ni se cambiaron roles, variables, permisos,
migraciones, worker o scheduler para esta verificación.

## Estado físico al cerrar la continuación sin teléfono

El titular confirmó que pudo entrar a Laboratorio ficticio TT-03 A. La observación
ADB del 28/11 a las 08:34 UTC mostró la pestaña Órdenes con cuatro órdenes del
Paciente Ficticio Aceptacion TT A. No se guardaron ni liberaron resultados.

La pasada física nueva **es parcial**. Queda pendiente recorrer en esta candidata
las búsquedas, filtro/vacío, detalle y dos recipientes, entrada de captura,
fallo/reintento de red y selector limitado a Químico. No se hicieron más acciones
ADB después de que el titular solicitara continuar sin teléfono. No se presenta
la aceptación Samsung del 10/11 (`ff4638b`, APK `d31c620`, backend `23d228f`) como
si fuera del APK nuevo. El antiguo recorrido A→B→A tampoco exige habilitar ahora
un laboratorio donde la cuenta sólo sea Dueño.

La implementación, compilación, pruebas automáticas y publicación están listas.
Para el cierre integral siguen pendientes esa pasada física final, revisión de
Luis Miguel e integración de los PR a main conservando HU-25. No se atribuye
aprobación humana ni fusión por tener CI verde. Se conservan estados históricos,
asignaciones, fechas y dependencias de ClickUp.
