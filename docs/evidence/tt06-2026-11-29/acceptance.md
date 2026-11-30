# TT-06 — foto nativa, IA y borrador, 29/11/2026

[TT-06](https://app.clickup.com/t/86bchrt1z). Sólo imagen y registros ficticios de
lidia-staging. Esta continuación resuelve el pendiente de extracción real de IA;
no atribuye la revisión de Luis Miguel ni la aceptación completa del APK.

## Resultado confirmado

El titular entró con Google al laboratorio ficticio A. El botón «Capturar
resultados» del detalle de la orden conserva una ruta web; al abrir primero el
recipiente de ORD-000002 se confirmó la pantalla de captura nativa. No se modificó
el código durante esta prueba.

La primera foto no mostró inicialmente el valor esperado. El titular sospechó
un encuadre o calidad insuficientes; no se presenta como causa técnica medida.
Con una foto nueva confirmó «IA: Completado», propuesta 44.5 u/demo, «Valor
revisado» 44.5, paciente ficticio A y ORD-000002 correctos. Tras la revisión humana
confirmó «Revisión guardada» y que, al reabrir el borrador, se conserva 44.5.
No se solicitó firmar ni liberar el informe.

El worker registró ExtractAiResultImageJob RUNNING/DONE a las 07:26:45–07:26:48
UTC y 07:31:01–07:31:04 UTC del 29/11/2026. DONE sólo acredita el fin del trabajo;
el contenido de la propuesta y la persistencia se acreditan por las confirmaciones
explícitas del titular en la interfaz nativa. No se leyó la base de datos ni se
afirma una captura independiente por ADB en esta continuación.

## Versiones y límites

- Web: b9518fd26186bac54167da9280143af4bf93e7bc, despliegue
  4faf00ad-6f8e-4ad2-b6c6-8c1b353474dc, SUCCESS, sin cambios staged.
- Worker: 23d228fb693560fcd7d45ae5d88c034a6de3252c, despliegue
  698fa1f5-afeb-4c20-864e-de92ec4ef193, SUCCESS. El titular actualizó la clave;
  su valor no se leyó ni publicó. No se efectuó otro despliegue.
- Base del APK verificada el 28/11: caeb63439447950c29ebd6d8ad2037ffe051ec1b,
  1.0.0-tt06.caeb634+1, SHA-256
  84721e269e20924db10148fd976c08f6b4c3fcbd67f5397130864eaa41377f62.
  No se recompiló ni reinstaló durante esta continuación. La huella instalada
  no se volvió a leer: ADB quedó limitado por un fallo de revisión automática
  por créditos del espacio de trabajo. Se usaron confirmaciones del titular.

Las pruebas previas de Google, PDF, aislamiento y red conservan su propia
[evidencia caeb634 / ab0011a](https://github.com/FreddyGP24/App-Movil-Integradora/blob/ab0011a0af1d1f4191040b56f9fc720212d57601/docs/evidence/tt06-2026-11-28/acceptance.md).
No se atribuyen al proveedor las cifras de otras ejecuciones ni se inventan
consumos de tokens de esta prueba.

## Pendientes de cierre

### Etiqueta lista para imprimir

La web confirmó ORD-000002, PAC-000001, el paciente ficticio A y el recipiente
recibido con código `M-90AFF6EAFC3243489E35721D245106BF`. Se generó su PDF web a
90 × 40 mm, margen 2 mm y referencia 300 dpi. El visor mostró la etiqueta,
pero su descarga automática no produjo un archivo local. La política del
navegador bloqueó además la exportación de la imagen. No se eludió ese bloqueo.

Se creó por separado un **PDF vectorial local nuevo**, con los datos ficticios
visibles ya verificados, usando Code 128, dos puntos por módulo a 300 dpi y
zonas blancas de diez módulos por lado. No se presenta como copia del PDF web.
Una página de 90 × 40 mm verificada con pypdf; renderizada a PNG con Poppler y
revisada visualmente, sin recortes. [Manifiesto de preparación](label-preparation.json).
El archivo de entrega queda fuera de Git, en output/pdf/TT-06 del checkout móvil.
El titular indicó después «omitamos la prueba fisica de la TT-06»: imprimir y
escanear esta etiqueta quedan omitidos por su decisión, sin acreditarse como
realizados ni aprobados. La generación del archivo no acredita impresión ni lectura
óptica física, ni sustituye validar el formato definitivo de la impresora del piloto.

### Aceptación restante

Obtener la revisión de cámara y captura de Luis Miguel en el APK de presentación,
y finalizar revisión/integración
de las entregas con CI de la versión que se integre. TT-06.04 conserva la revisión
pendiente; TT-06.05 tiene identificación técnica y mantiene su requisito TT-06.04.
No se alteran responsables, fechas, dependencias ni estados por esta aceptación
parcial. Sin credenciales, serial, contactos, enlaces firmados o datos clínicos
reales en esta evidencia.
