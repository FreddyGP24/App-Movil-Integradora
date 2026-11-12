# HU-15 — aceptación física en Samsung, 10/11/2026

Historia: [HU-15 — Consultar órdenes, pacientes y muestras desde la app móvil](https://app.clickup.com/t/86bchrr67).
Responsable: Freddy. Revisor: Luis Miguel. **Aceptación parcial: Recepción y revisión/integración del backend pendientes.**

## Versión comprobada

- Samsung SM-S721B, Android 16; número de serie omitido.
- APK profile `1.0.0-tt06.d31c620+1`, paquete `com.lidia.labflow_mobile`.
- Código compilado: `d31c620b8e6dcdffe91c9938d69737fe4743c56c`.
- SHA-256 del APK conservado: `9262ef415553494adee3d39ada5036efcd98a4db337b0e1e772e0f8d789b4156`.
- API HTTPS: `https://labflow-saas-production.up.railway.app/api/v1`.
- Backend candidato `23d228fb693560fcd7d45ae5d88c034a6de3252c`, proyecto `lidia-staging`; despliegue web `1618b583-c534-4d12-85b4-631da3667946`. Railway confirmó los servicios en SUCCESS y sin cambios staged durante esta sesión.

El titular inició sesión directamente y autorizó expresamente los toques y búsquedas ficticias mediante ADB. Autorizó por separado una desconexión breve de Wi-Fi/datos para probar recuperación. No se introdujeron contraseñas mediante herramientas ni se extrajeron tokens.

## Datos ficticios y comparación web

Paciente existente PAC-000001, **Paciente Ficticio Aceptacion TT A**, nacimiento 1990-01-01, sexo Otro, laboratorio ficticio TT-03 A.

La primera preparación, ORD-000003 (`01a1c728-5568-72b3-b6e1-e091eb05d707`), tenía dos requisitos en un estudio. La web explicó que el piloto sólo admite una muestra principal por estudio; no se forzó esa limitación ni se borró la orden.

Se creó **ORD-000004** (`01a1c72b-c187-73fa-ac9c-7c635ba8035b`) con dos estudios distintos, cada uno con un recipiente. Precio cero, sin uso clínico. Sus recipientes permanecen **preparados**, sin toma/recepción biológica registrada y sin resultados guardados.

| Muestra | Recipiente | Estudio asociado |
| --- | --- | --- |
| M-40A0B61F8A7547F39E2DABF9D1990737 | Recipiente ficticio HU-15 DOS | QA-HU15-20261110 — PRUEBA FICTICIA HU-15 SEGUNDO ESTUDIO - SIN USO CLINICO |
| M-B451D01470664A8E89BBF9900B2DA2B4 | Tubo ficticio vacio | QA-TT06-20261028 — PRUEBA FICTICIA TT-06 - SIN USO CLINICO |

La consulta web y el teléfono mostraron el mismo paciente, folio, estudios, recipientes y estados. El nuevo estudio ficticio es `01a1c729-9093-7181-853b-f1297c8f5544`; sus parámetros y referencias son exclusivamente de simulación de software.

## Resultados observados directamente

| Comprobación | Resultado y evidencia |
| --- | --- |
| HU-15.01 búsqueda por folio | ORD-000004 devuelve una orden del paciente ficticio A. `folio-resultado.png`. |
| HU-15.01 búsqueda por paciente | `Aceptacion TT A` devuelve las cuatro órdenes ficticias A, incluida ORD-000004. `busqueda-paciente.png`. |
| HU-15.01 filtro y actualización | Cancelado devuelve cero órdenes con mensaje explícito; Todos los estados y Actualizar recuperan las cuatro órdenes. `filtro-cancelado.png`, `actualizar-lista.png`. |
| HU-15.02 detalle real | Paciente, folio, estudios y estado coinciden con la web de staging. `orden4-detalle.png`, `orden4-recipientes.png`. |
| HU-15.03 dos recipientes | Cada tarjeta abre su propio código y únicamente su estudio; muestra preparada indica Sin toma registrada. `muestra-dos.png`, `muestra-tubo.png`. |
| HU-15.04 carga, fallo y reintento | Se observó carga al cambiar filtros. Con ambos radios apagados, Actualizar muestra mostró No fue posible comunicarse con el servidor y Reintentar. Tras restaurarlos, el reintento recuperó el mismo código, paciente y ORD-000004. `sin-red-error.png`, `reintento-muestra.png`, `network-state.json`. |
| HU-15 aislamiento A/B | Al cambiar a B desaparecen las órdenes de A y se limpia la búsqueda. B devuelve cero órdenes. Regresar a A recupera sus cuatro órdenes. `ordenes-b.png`, `a-ordenes-restauradas.png`. |
| Recurso ajeno en API real desde APK | En B, la consulta manual del código válido M-B451D01470664A8E89BBF9900B2DA2B4 de A devuelve No se encontró esa muestra en el laboratorio activo, sin mostrar identidad. `muestra-ajena-rechazada.png`. Es consulta manual; no acredita escaneo por cámara. |
| Orden ajena por UUID en web | La misma URL de ORD-000004 funciona bajo A, devuelve página 404 bajo B y vuelve a funcionar al restaurar A. `orden-ajena-web-404.png`. Esta comprobación web no se presenta como una llamada bearer a `/api/v1/ordenes/{id}`. |
| HU-15.05 entrada del químico | Desde el recipiente DOS abre captura nativa con su código y estudio. Al estar preparado, muestra el bloqueo de guardado hasta recepción. No se escribió ni guardó un resultado. `entrada-captura-quimico.png`. |

Wi-Fi y datos tenían estado 1 antes de la prueba, 0 durante ella y 1 después; no hubo errores de restauración. Web y Samsung se dejaron en el laboratorio A.

## Comandos y pruebas conservadas

El 28/10/2026 se ejecutaron `flutter test --no-pub --reporter expanded test/hu15_test.dart test/hu15_detail_test.dart test/hu15_sample_test.dart test/hu15_states_test.dart test/hu15_actions_test.dart`: **31 correctas**. La candidata backend pasó `php vendor/bin/phpunit --testsuite Unit,Feature --do-not-cache-result`: **605 pruebas / 6218 aserciones**. Son resultados fechados de esa ejecución; no se presentan como una nueva ejecución del 10/11.

Esta sesión verificó `adb devices`, `getprop ro.product.model`, `getprop ro.build.version.release`, `dumpsys package com.lidia.labflow_mobile`, el SHA-256 del APK, capturas con `exec-out screencap -p`, navegación con `input tap/text/keyevent/swipe` y los estados de conectividad antes/durante/después. Los auxiliares y registros completos quedan ignorados bajo `build/evidence/hu15-2026-11-10/`; no se publican números de serie, credenciales, capturas de autenticación o de pacientes ajenos a la prueba.

No hubo cambios de código de aplicación, dependencias ni esquema por esta entrega documental. Validación de entrega: JSON legible y `git diff --check`.

## Pendientes reales

1. Probar Recepción contra staging: el titular informó que no dispone de esa cuenta. Las regresiones locales de rol y la CI previas siguen siendo evidencia automática, sin sustituir esta comprobación física pendiente.
2. Revisión de Luis Miguel, sin atribuirle aprobación por la ejecución asistida.
3. Revisar CI y completar la integración del [PR backend #28](https://github.com/BrayanLopezY/labflow-saas/pull/28) hacia main. Al consultar GitHub en esta sesión seguía abierto, con base main.

La parte móvil HU-15 ya figura en origin/main mediante el merge `aca0472` del PR #4; el estado histórico complete de ClickUp no elimina los pendientes anteriores. El fallo de cámara de TT-06 se conserva por separado y no se usa para negar los criterios de consulta observados aquí.
