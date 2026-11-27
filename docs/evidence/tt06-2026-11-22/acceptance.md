# TT-06: escaneo óptico correcto en Xiaomi

El 22/11/2026, con APK d31c620 (1.0.0-tt06.d31c620+1) y staging 23d228f, el titular apuntó la cámara del Xiaomi 2201116PG / Android 13 a la etiqueta ficticia de ORD-000001. Confirmó que la lectura fue por cámara, sin escribir el código.

La captura posterior, revisada, muestra lectura pausada tras detección, el código M-0AD83E8FBFA34445AAF7D92CFFD34463, paciente ficticio A, ORD-000001, recipiente y estudio ficticios correctos y estado Recibida. El control de confirmar identidad aún está sin marcar: no se atribuye una acción posterior ni el recorrido completo a esta imagen.

No fue necesario modificar el lector. Este resultado corresponde al Xiaomi; no demuestra que se haya corregido la incidencia previa del realme. La identidad y huella del APK siguen en docs/evidence/tt06-2026-10-23; no se genera un APK nuevo.

## Captura y PDF comprobados en la misma pasada

Después de confirmar la identidad ficticia, el titular guardó Parametro demo = 43.5 u/demo. La pantalla mostró «Borrador guardado. Revisión 2.» y fecha 22/11/2026 12:59:26; la revisión web consultada por separado mostró el mismo valor. El botón Revisar captura quedó deshabilitado porque ya no había cambios sin guardar. No se reproduce una pérdida de borrador ni se cambia código por ese estado esperado. Evidencia: borrador-revision2.png.

Tras la preparación ficticia autorizada de HU-25 y la liberación por la aplicación web normal, el visor del Xiaomi abrió la versión 1 de ORD-000001 con paciente y 43.5 correctos. Coincide visualmente con el PDF web descargado y renderizado mediante Poppler: versión 01a204a2-8d36-72db-9b18-9e527adce539 y huella del contenido ba4f7bd3f806b49b750e6df53eac68bc5c4debd4e7e2c9585833d4b51e01caa0. SHA-256 de los bytes del PDF web: 8cdc035a320877fc2f340d8a3ee82195bf4fb5603ed52f01f5697f34bbe36f1c. Evidencia: pdf-version1.png. Un enlace emitido por el menú nativo devolvió esos mismos bytes; no se envió a un destinatario.

IA con foto tomada desde esta instalación y la revisión de Luis Miguel siguen pendientes. Estos resultados cubren escaneo, borrador y visor; no acreditan aún la aceptación integral de TT-06. La preparación de datos ficticios no sustituyó permisos ni la revisión humana y conservó el código desplegado 23d228f.

Sólo documentación y datos ficticios. No se publican serial, credenciales ni imágenes del entorno captadas por la cámara. Tarea: https://app.clickup.com/t/86bchrt1z

## Reanudación del 27/11/2026

Se comprobó por ADB el mismo Xiaomi y APK. Al abrir la app habitual, la sesión anterior ya no era válida y apareció el acceso sin recuperar datos de la vista anterior. El titular entró con Google en el laboratorio A. Un intento anterior se había hecho en TT-04 QA (paquete independiente); se abrió el paquete habitual sin reinstalar ni borrar datos y allí el acceso funcionó.

ORD-000001 ya estaba completada tras liberar el PDF: no ofrece captura ordinaria. El servidor exige el flujo de nueva versión para una corrección. Se continuó con ORD-000002 y su muestra ficticia recibida, sin reabrir ni alterar la orden liberada.

La petición de imagen desde el teléfono llegó al worker el 27/11 a las 07:52:51 UTC y terminó a las 07:52:52 UTC, con estado funcional fallido. La consulta web independiente de esa ejecución mostró ACCESO_IA; el extractor mapea ese código exclusivamente a respuesta 401/403 del proveedor. No es evidencia de imagen ilegible ni de falta de cuota. No hubo propuesta utilizable ni se confirmó un resultado de IA en el borrador. Captura sanitizada: ia-acceso-rechazado.png. El titular indicó que ahora no puede revisar la clave de pruebas del worker.

Para retomar: el equipo debe revisar OPENAI_API_KEY en lidia-staging / lidia-worker y aplicar una clave válida con acceso a Responses, sin compartirla en chat. Después volver desde captura manual a la pantalla de IA, tomar una nueva imagen ficticia y revisar explícitamente la propuesta antes de guardarla. No se borró la ejecución fallida, no se reintentó automáticamente ni se le atribuye aprobación humana. La aceptación de IA y revisión de Luis Miguel permanecen pendientes.
