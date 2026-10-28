# TT-04 / TT-06 — repetición física del 28/10/2026

Estado: en curso. No acredita cierre de las historias ni revisión de Luis Miguel.

## Versión y entorno

- APK original: d31c620b8e6dcdffe91c9938d69737fe4743c56c, versión 1.0.0-tt06.d31c620+1, profile.
- SHA-256: 9262ef415553494adee3d39ada5036efcd98a4db337b0e1e772e0f8d789b4156.
- Teléfono: realme RMX5566, Android 16. Se omite el número de serie.
- La actualización inicial falló por firma distinta. El titular autorizó expresamente desinstalar LabFlow y reinstalar el APK. Ambas operaciones terminaron en Success; Android confirmó la versión. La app QA independiente de HU-25 se conservó. La desinstalación eliminó los datos locales de LabFlow; no se borraron datos de la nube.
- Backend: 23d228fb693560fcd7d45ae5d88c034a6de3252c en lidia-staging. Web, worker y scheduler publicados; las once migraciones finalizaron el 27/10. La conciliación autorizada de permisos quedó confirmada el 28/10 en el despliegue 8884552a-c114-4a33-be2c-e145b729e4a1: «GRANTs del rol de aplicación conciliados tras migrar; sin DELETE clínico».
- Salud HTTPS /up: 200. GET /api/v1/auth/me sin credenciales: 401. No son pruebas de repetición de un token ni de expiración.

## Datos ficticios preparados mediante la web

El laboratorio A no tenía estudios ni órdenes. Se creó y revisó un estudio exclusivo de software QA-TT06-20261028, «PRUEBA FICTICIA TT-06 - SIN USO CLINICO», con precio cero, Parametro demo numérico en u/demo, referencia ficticia 0–100 y método explícitamente no clínico. Se utilizó el paciente ficticio existente PAC-000001. No se modificaron otros pacientes.

- Orden: ORD-000001, 01a18379-2ae7-7276-bab9-ecb6c494be70.
- Muestra: 01a18379-61a2-719b-b29a-6d5a7a0ac8b2.
- Código: M-0AD83E8FBFA34445AAF7D92CFFD34463.
- Recipiente ficticio vacío, volumen no aplicable. Los eventos de toma/recepción son simulación sobre este registro ficticio; no se recolectó material biológico.

## Resultados comprobados hasta ahora

1. El titular accedió al laboratorio A desde el APK y reportó «Sin órdenes» antes de preparar los datos. Tras crear la orden pudo abrir su muestra.
2. La cámara abre, pero el titular informó que no leyó la etiqueta ni en la vista previa web ni al mostrar una versión ampliada. Se registra como **fallo de escaneo**, sin atribuir todavía una causa al dispositivo, a la app o al encuadre.
3. El original SVG se conservó y se renderizó con mayor resolución sin alterar el patrón de barras. Un lector independiente, zxing-cpp 3.0.0, decodificó Code 128 válido y el texto exacto esperado. Ese resultado no acredita lectura en Android.
4. La búsqueda manual del código mostró al titular el paciente ficticio y ORD-000001 correctos. Es una prueba de consulta manual separada del escaneo.
5. El titular guardó 42.5 desde la app. La web mostró el mismo valor y «Último guardado: 28/10/2026 11:26 -06:00». El borrador sigue editable; Revisar captura se deshabilita al no haber cambios nuevos.
6. La sonda del proveedor real, con imagen ficticia generada en memoria, pasó en el despliegue worker 4b66130d-2d10-4f60-9e7a-8e73f768e7b4: IA_REAL_VERIFICADA; modelo gpt-5.4-mini-2026-03-17, 630 tokens de entrada y 145 de salida. Es una prueba del proveedor; la foto y revisión desde el APK se registran aparte.

## Pendientes

Resolver y repetir el escaneo físico; completar foto/IA revisada desde este APK, PDF de la misma versión web, errores de red, expiración y cierre de sesión. Falta la revisión de Luis Miguel y la integración de PR pendientes. No se atribuye aprobación de otros integrantes.

No se versionan contraseñas, claves de proveedor, tokens, enlaces firmados, capturas del selector Google, bases de datos ni registros completos del teléfono. La herramienta de diagnóstico quedó únicamente bajo build/, sin modificar pubspec.lock ni dependencias de la app.
