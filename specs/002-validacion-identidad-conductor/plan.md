# Plan 002 — Validación de identidad del conductor
Estado: borrador para aprobar (2026-12-21)

El plan es **conjunto con la 001** y está en `specs/001-comision-por-carrera/plan.md`: decisiones,
modelo de datos, reglas, funciones, lista de archivos, permisos, pruebas, pasos manuales y orden de
publicación. Aquí solo va lo propio de la 002 y dónde está cada parte.

## Qué cubre cada parte
| Parte | Dónde en el plan conjunto | RF de la 002 |
|---|---|---|
| Condición única en dos niveles; identidad en `conductores_estado/{uid}` | D-2, D-3, sección 2 | RF-1, RF-33, RF-35 |
| Sin avisos, sin lectura de abiertas y sin presencia sin validar; borrado de presencia | sección 3 (reglas 1 y 3), sección 4 (`onConductorEstadoCambiado`, `repartirSolicitud`), D-9 | RF-2, RF-40 |
| No contraofertar ni quedar asignado sin validar | D-1, sección 4 (funciones invocables) | RF-3, RF-44 |
| Foto aprobada en `solicitudes` y `contraofertas`; la del conductor no se copia | D-1, sección 3 (regla 2), `asignacion.js` | RF-28, RF-45 |
| Capturas privadas y foto aprobada | sección 2 (Storage), sección 3 (`storage.rules`) | RF-34, RF-38 |
| Envío, decisión, desbloqueo, cambio de foto, retiro, cuenta eliminada | sección 4 (`identidad.js`, `identidad*`, `onUsuarioConductorCambiado`, `onCuentaEliminada`) | RF-8, RF-13, RF-18 a RF-26, RF-31, RF-32, RF-37 |
| Pantallas del conductor y del administrador | sección 6 | RF-6, RF-9 a RF-12, RF-14 a RF-17, RF-25, RF-27, RF-29, RF-30 |

## Decisiones propias de la 002
- **Capturas con `image_picker`** (cámara frontal preferida, sin galería) y control de una sola cara
  con ML Kit, que ya está en el proyecto (D-11). Sin dependencias nuevas.
- **El envío lo confirma el servidor:** la app sube las 3 capturas a `validaciones/{uid}/{envioId}/`
  y después llama a `identidadEnviar(envioId)`. El servidor comprueba que estén las 3, copia la foto
  de perfil a `referencia.jpg`, borra carpetas de envíos sin terminar y deja "En revisión" en una
  transacción: tocar enviar dos veces o desde dos teléfonos deja un solo envío (RF-13, RF-24, CA-24).
  Descartado: que la app escriba el estado (el conductor podría ponerse "validada").
- **Foto de perfil que se puede comparar:** si `usuarios.foto` no está en `usuarios/{uid}/` de
  Storage (por ejemplo, la foto de Google), la app pide subir una antes (RF-10).
- **Cambio de foto detectado por el servidor:** `onUsuarioConductorCambiado` compara la foto de
  `usuarios` con `fotoPerfilAprobada`. Cubre el modo cliente, las versiones viejas y las apps
  modificadas (RF-31). La app además avisa antes (RF-25) y lo impide en carrera o en revisión (RF-29,
  RF-30).
- **Decisiones con condición de envío:** `identidadDecidir` recibe el `envioId` que vio el
  administrador y en una transacción solo decide si sigue siendo el envío "En revisión" (RF-24).
- **Autorización versionada:** el texto vive en la app con una constante de versión
  (`identityConsentVersion`); `identidadAutorizar` guarda versión y hora del servidor (RF-8).
- **Bloqueado → soporte:** se reutiliza el chat de soporte (`SupportChatRepository`) (RF-21).
- **Avisos:** a los administradores, `identidad_por_revisar` (desde `identidadEnviar`) y la alerta
  con la app abierta de `support_alerts_service.dart`, que pasa de `solicitudConductor` a envíos "En
  revisión"; al conductor, `identidad_aprobada`, `identidad_rechazada` e `identidad_desbloqueada`. Sin
  capturas ni enlaces en avisos ni registros (RF-39).

## Archivos propios de la 002 (incluidos en la sección 7 del plan conjunto)
- Crear: `functions/identidad.js`, `functions/identidad.test.js`,
  `lib/domain/models/identity_review.dart`, `lib/data/services/identity/identity_service.dart`,
  `lib/data/repositories/identity/identity_repository{,_firebase}.dart`,
  `testing/fakes/fake_identity_repository.dart`,
  `lib/ui/identity_validation/view_models/identity_validation_view_model.dart`,
  `lib/ui/identity_validation/widgets/{identity_validation_screen,identity_status_banner}.dart`,
  `lib/ui/admin_identity/view_models/admin_identity_view_model.dart`,
  `lib/ui/admin_identity/widgets/{admin_identity_list_view,admin_identity_review_screen}.dart` y
  sus pruebas.
- Modificar: `storage.rules`, `rules-tests/storage.test.js`, `firestore.rules` (claves de foto del
  conductor), `functions/index.js`, `ios/Runner/Info.plist` (texto de la cámara),
  `lib/ui/account/view_models/edit_profile_view_model.dart`,
  `lib/ui/account/widgets/{edit_profile_screen,account_header}.dart`,
  `lib/ui/driver_home/widgets/driver_home_screen.dart` (alerta "Validar identidad"),
  `lib/ui/admin_home/{view_models/admin_home_view_model,widgets/pending_list,widgets/admin_navigation}.dart`,
  `lib/data/services/notifications/support_alerts_service.dart`,
  `lib/routing/{app_routes,notification_tap_handler}.dart`, `lib/core/constants/rutas_app.dart`,
  `lib/config/dependencies.dart`.

## Permisos ("Pregunta antes") propios de la 002
Ya están en la sección 8 del plan conjunto: `storage.rules` (2), claves de foto en `solicitudes` (3),
borrado de presencias (6), `Info.plist` (8). Además: política de privacidad, declaraciones de datos en
las tiendas y revisión del abogado (paso manual 8), que lo hace el usuario.

## Pruebas propias de la 002
- Functions: transiciones de `identidad.js` (CA-10, CA-11, CA-14, CA-17 en lógica), un envío por
  `envioId`, primera decisión gana.
- Reglas: CA-3, CA-4, CA-13, CA-15 (Firestore) y capturas privadas, sin reemplazo ni borrado, y
  `fotos_aprobadas` sin escritura (Storage).
- Dart: ViewModel de validación (sin autorización no hay cámara; sin cara o con dos caras se repite
  sin gastar intento; sin red permite reintentar), pantalla sin opción de galería, alerta en el
  inicio, aviso antes de cambiar la foto, revisión del administrador (rechazo sin motivo deshabilitado;
  segundo administrador ve "ya se resolvió").
- Manual: CA-21 en Android e iPhone reales (fotos, rechazo por fotos y por placa, bloqueo,
  desbloqueo, cambio de foto, retiro de la autorización); CA-20 en pequeño, grande y tablet, claro y
  oscuro.

## Lo que falta comprobar (002)
- Que `image_picker` con `ImageSource.camera` no deje elegir una foto guardada en ninguna app de
  cámara de Android (riesgo de la spec): se prueba en dispositivos reales.
- Que el token de descarga que pone el servidor en `fotos_aprobadas/` funcione como URL pública para
  versiones viejas de la app (se prueba en 002-T3 con el emulador de Storage y en dispositivo).
- Que `firebase-functions/v1` `auth.user().onDelete` exista en la versión instalada de
  `firebase-functions` (se comprueba en `functions/node_modules` en 002-T3).
