# HU-15 — recorrido físico aprobado en Xiaomi, 28/11/2026

Historia: [HU-15](https://app.clickup.com/t/86bchrr67). Esta pasada completa el
pendiente de dispositivo de la [continuación sin teléfono](acceptance.md).
No sustituye la revisión de Luis Miguel ni la integración de los PR.

## Pareja efectivamente probada

- Xiaomi 2201116PG, Android 13. APK `1.0.0-tt06.caeb634+1`, fuente
  `caeb63439447950c29ebd6d8ad2037ffe051ec1b`, instalación por actualización correcta.
- SHA-256 del APK instalado, calculado en el dispositivo, coincide con la copia
  de entrega: `84721e269e20924db10148fd976c08f6b4c3fcbd67f5397130864eaa41377f62`.
- API real de lidia-staging: `b9518fd26186bac54167da9280143af4bf93e7bc`, despliegue
  `4faf00ad-6f8e-4ad2-b6c6-8c1b353474dc`, SUCCESS, confirmado antes y después de HU-15,
  sin cambios preparados. No se reemplazó el despliegue del equipo.
- El titular realizó los toques: Xiaomi permitió lectura/capturas por ADB, pero
  rechazó la inyección de entrada. No se cambiaron protecciones del teléfono.
  Las confirmaciones del titular y las observaciones se distinguen en el JSON.

## Resultado por recorrido

| Comprobación | Evidencia de esta candidata |
| --- | --- |
| Acceso | El titular confirmó Google; laboratorio A y cuatro órdenes observados por ADB. |
| Búsqueda | El titular confirmó ORD-000004 tanto por folio como por «Aceptacion TT A». La captura posterior encontró el detalle ya abierto, no el resultado de búsqueda; no se presenta como captura de ambas consultas. |
| Detalle | ORD-000004, Paciente Ficticio Aceptacion TT A, dos estudios y dos recipientes observados. |
| Recipiente DOS | Orden/paciente propios y sólo el segundo estudio ficticio asociados, confirmados y observados. |
| Primer recipiente y captura | Tubo ficticio vacio y estudio TT-06 correctos. La pantalla nativa conserva paciente, orden y código de muestra. El estado preparada impide guardar y muestra la instrucción de recibirla primero. |
| Filtro y vacío | Cancelado, búsqueda vacía y «Sin órdenes / 0 órdenes» observados; confirmado por el titular. |
| Error de conexión | Con autorización específica, Wi-Fi se apagó brevemente. La app mostró «No fue posible comunicarse con el servidor.» y «Reintentar». |
| Recuperación | Wi-Fi restaurado; «Reintentar» recuperó las cuatro órdenes de A sin volver a iniciar sesión, confirmado y observado. |
| Perfil y selector | El titular confirmó QUIMICO en A. El selector observado ofrece sólo A/QUIMICO; B, donde la cuenta era Dueño, queda excluido. El nombre visible de la cuenta no sustituye la membresía del laboratorio. |

El Wi-Fi volvió a 1 y los datos móviles permanecieron en 0, exactamente como al
inicio. Se preparó una restauración automática y se solicitó restaurar antes del
límite al observar el error. El registro incluye las horas UTC; corresponden al
28/11 en America/Mexico_City. No se escribieron ni guardaron resultados ni se
registró toma/recepción de los recipientes preparados.

Los rechazos por UUID ajeno, selección forzada, tokens anteriores y pérdida de
rol conservan su evidencia automática identificada por commit. No se afirma
haber manipulado un bearer o un UUID desde esta interfaz física. No se necesita
una cuenta de Recepción para aceptación positiva ni habilitar B como Dueño.

Registro: [xiaomi-acceptance.json](xiaomi-acceptance.json). Capturas ficticias:
[recipiente DOS](xiaomi/sample-two.png), [captura protegida](xiaomi/capture-identity.png),
[filtro vacío](xiaomi/status-filter.png), [error de red](xiaomi/network-error.png).
No se publican XML crudos, serial, correo, contraseñas, tokens ni enlaces firmados.

**Comprobaciones funcionales físicas de HU-15: aprobadas.** Quedan revisión de
Luis Miguel e integración a main conservando el arreglo HU-25. TT-06 continúa
separada: la clave de IA sigue pendiente y Luis Miguel revisará cámara/captura
después; no se reintentó el proveedor ni se atribuye su aprobación.
