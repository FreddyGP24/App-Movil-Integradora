# TT-06 — continuación en Xiaomi, 28/11/2026

Tarea: [TT-06](https://app.clickup.com/t/86bchrt1z). Sólo cuentas y registros
ficticios de lidia-staging. No se atribuye una revisión de Luis Miguel.

APK `1.0.0-tt06.caeb634+1`, fuente
`caeb63439447950c29ebd6d8ad2037ffe051ec1b`, profile interno. El SHA-256 calculado
en el APK instalado coincide con la entrega:
`84721e269e20924db10148fd976c08f6b4c3fcbd67f5397130864eaa41377f62`.
Actualización correcta del Xiaomi 2201116PG / Android 13, conservando datos;
no hubo desinstalación. API `b9518fd26186bac54167da9280143af4bf93e7bc`, despliegue
`4faf00ad-6f8e-4ad2-b6c6-8c1b353474dc`, SUCCESS.

## Comprobaciones de esta pasada

- Al abrir tras la actualización se observó Acceso y «Tu sesión ya no es válida»;
  el titular entró con Google y confirmó A. La candidata reúne HU-15 y el arreglo
  HU-25; 220 Flutter correctas / 11 optativas omitidas, integración HTTP real y
  análisis de 11 archivos sin incidencias en su validación de compilación.
- [HU-15 en este mismo APK](../hu15-2026-11-28/xiaomi-acceptance.md): búsquedas,
  detalle/dos recipientes, identidad de captura, filtro/vacío, error/reintento y
  selector exclusivo Químico correctos. La muestra preparada bloqueó guardar.
  No se escribieron ni liberaron resultados. Wi-Fi/datos quedaron como al inicio.
- Cámara: el titular confirmó lectura óptica del Code 128 ficticio de ORD-000004
  con la imagen ampliada. Indicó dificultad con la miniatura reducida del chat y
  aclaró que todavía no era una etiqueta impresa ni la etiqueta web a tamaño
  normal. **La lectura de una etiqueta impresa a tamaño real sigue sin probar.**
  La revisión del código encontró la configuración de escáner existente; no se
  modificó la app ni se atribuyó el problema a una resolución de cámara medida.
- El visor nativo abrió ORD-000001, PDF versión 2, paciente ficticio A y
  «Parametro demo 45.5 u/demo», confirmado por el titular y observado por ADB.
  [Captura ficticia del visor](report-v2.png). La corrección es manual ficticia,
  no procede de IA ni tiene uso clínico.
- Compartir abrió el menú nativo; el titular lo canceló y confirmó «Compartición
  cancelada. No se confirmó el envío». No eligió destinatarios. Esta confirmación
  de interfaz no se presenta como una consulta independiente nueva de auditoría;
  la aceptación auditada del 27/11 se conserva con su propio APK/backend.

## Pendientes reales

El titular confirmó que OPENAI_API_KEY del worker sigue pendiente de corrección.
El último intento registrado del proveedor fue 401/403; **no se reintentó IA**,
no hubo gasto nuevo del proveedor ni propuesta/guardado de IA en esta pasada.
Luis Miguel revisará cámara/captura después. Falta la foto nativa con IA real,
revisión humana y borrador confirmado, etiqueta ficticia impresa a tamaño real,
y revisión/integración de las entregas pendientes.

TT-06 y sus subtareas dependientes de esa aceptación permanecen en curso. La
identificación técnica del APK está acreditada; no equivale a aceptación integral
del teléfono de presentación. No se cambiaron permisos web, roles, variables,
esquema ni el despliegue del equipo. Sin serial, correos, credenciales, enlaces
firmados ni datos clínicos reales publicados. [Registro estructurado](acceptance.json).
