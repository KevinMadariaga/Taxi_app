# Tareas 002 — Validación de identidad del conductor
Plan: `specs/002-validacion-identidad-conductor/plan.md`, que remite al plan conjunto
`specs/001-comision-por-carrera/plan.md`. Orden global (sección 9 del plan conjunto):
001-T1 → 001-T2 → 002-T1 → 001-T3 → 002-T2 → 001-T4 → 001-T5 → 001-T6 → 002-T3 → 001-T7 → 002-T4 →
001-T9 → 001-T8 → 002-T5 → 002-T6 → 002-T7 → 001-T10 → 002-T8.
El cambio del 2026-12-22 de la 002 (fase previa, RF-46 a RF-48) va en las tareas conjuntas
001-T12 a 001-T21 de `specs/001-comision-por-carrera/tasks.md` (plan conjunto, sección 14).

Para todas: primero las pruebas, una tarea por llamada, rama `dev`, sin publicar, sin commit y sin
escribir datos de producción. "Hecho cuando" incluye siempre `flutter analyze` limpio y `flutter test`
en verde. ⚠ = toca algo de "Pregunta antes" y necesita el permiso de la sección 8 del plan conjunto.

## 002-T1 — Identidad en el servidor (lógica pura) ☑ hecha 2026-12-21
- Objetivo: `functions/identidad.js` con las transiciones: autorizar, enviar, decidir (aprobar,
  rechazar por fotos o por datos), desbloquear, cambio de foto, retirar autorización y cuenta
  eliminada. Sin tocar `index.js`.
- RF: 13, 18, 19, 21, 22, 24, 26, 31, 32, 35, 37. CA: 10, 11, 12, 14, 17 (lógica).
- Archivos: crear `functions/identidad.js`, `functions/identidad.test.js`.
- Pruebas primero: tercer rechazo por fotos → bloqueada; rechazo por placa no gasta intento;
  desbloquear → sin validar con 3 intentos, sin aprobar; aprobar → validada, `activadoEn`, foto
  aprobada; decidir un `envioId` que ya no está en revisión → "ya se resolvió"; cambio de foto desde
  validada → sin validar con 3 intentos; con 2 rechazos → 1 intento; bloqueada → sigue bloqueada;
  retirar con 2 rechazos → 1 intento y sin envío; enviar sin autorización o bloqueado → error.
- Hecho cuando: `cd functions && npm test` en verde.

## 002-T2 ⚠ — Reglas de Storage y foto del conductor en `solicitudes` ☑ hecha 2026-12-21
- Objetivo: `validaciones/` y `fotos_aprobadas/` en `storage.rules`; en `firestore.rules`, que el
  conductor asignado no cambie `conductor.foto|fotoUrl|photoUrl|photo|imagen` desde la entrada en
  vigor (lo demás de las reglas es 001-T3).
- RF: 28, 34, 38. CA: 13, 15.
- Archivos: modificar `storage.rules`, `firestore.rules`, `rules-tests/storage.test.js`,
  `rules-tests/comision_identidad.test.js`.
- Pruebas primero: el dueño sube `1.jpg` una vez y no puede volver a subirla, leerla ni borrarla;
  cliente y otro conductor no la leen; un administrador sí; nadie de la app escribe en
  `fotos_aprobadas/`, cualquiera con sesión la lee; el asignado no cambia ninguna de las 5 claves de
  foto y sí su posición.
- Hecho cuando: `cd rules-tests && npm test` en verde.

## 002-T3 ⚠ — Funciones de identidad ☑ hecha 2026-12-21
- Objetivo: `identidadAutorizar`, `identidadEnviar`, `identidadRetirarAutorizacion`,
  `identidadDecidir`, `identidadDesbloquear`; la parte de foto de `onUsuarioConductorCambiado`;
  `onCuentaEliminada` (`firebase-functions/v1`, comprobar que exista en la versión instalada); copia a
  `fotos_aprobadas/` con token de descarga; borrado de capturas al decidir; avisos al conductor y a
  los administradores, sin capturas ni enlaces.
- RF: 8, 13, 18 a 24, 26, 31, 32, 35, 37 a 39. CA: 1, 7, 10 a 12, 14, 17, 24.
- Archivos: modificar `functions/index.js`, `functions/identidad.js` y su prueba.
- Pruebas primero (en `identidad.js`): qué rutas de Storage se borran en cada decisión y al retirar;
  el texto de cada aviso no contiene `validaciones/` ni URLs; un envío sin las 3 capturas se rechaza.
- Hecho cuando: `cd functions && npm test` en verde.

## 002-T4 — Datos de la app: identidad ☑ hecha 2026-12-21
- Objetivo: modelo `IdentityReview`; `identity_service.dart` (subir capturas a
  `validaciones/{uid}/{envioId}/`, funciones invocables, envíos pendientes y decisiones del
  administrador); repositorio y falso; registro en `config/dependencies.dart`. Los campos de identidad
  de `DriverStatus` ya llegan en 001-T7.
- RF: 6, 8, 13, 15, 16, 19, 23 (lado app). CA: 9 (lectura).
- Archivos: crear `lib/domain/models/identity_review.dart`,
  `lib/data/services/identity/identity_service.dart`,
  `lib/data/repositories/identity/identity_repository{,_firebase}.dart`,
  `testing/fakes/fake_identity_repository.dart` y sus pruebas; modificar `lib/config/dependencies.dart`.
- Pruebas primero: pendientes ordenadas de la más antigua a la más reciente; lectura de motivos e
  intentos; errores de red y "ya se resolvió" → `Result.error` en español.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 002-T5 ⚠ — Pantalla "Validar identidad" del conductor ☑ hecha 2026-12-21
- Objetivo: `ui/identity_validation/`: autorización separada de los términos (RF-8, RF-9), foto de
  perfil válida antes (RF-10), 3 capturas con la cámara frontal y sin galería, con control de una
  cara (RF-11, RF-12), reintento sin gastar intento (RF-14), "En revisión" (RF-13), rechazo con motivo
  e intentos (RF-19), bloqueado → chat de soporte (RF-21), retirar la autorización (RF-37); alerta
  "Validar identidad" en el inicio del conductor cada vez que entra (RF-6), aparte del aviso de saldo
  y de la pausa; ruta y toques de avisos; texto de la cámara en `Info.plist`.
- RF: 5, 6, 8 a 14, 19, 21, 37. CA: 7, 8, 10, 20, 24.
- Archivos: crear `lib/ui/identity_validation/view_models/identity_validation_view_model.dart`,
  `lib/ui/identity_validation/widgets/{identity_validation_screen,identity_status_banner}.dart` y sus
  pruebas; modificar `lib/ui/driver_home/widgets/driver_home_screen.dart`,
  `lib/routing/{app_routes,notification_tap_handler}.dart`, `lib/core/constants/rutas_app.dart`,
  `ios/Runner/Info.plist` (solo `NSCameraUsageDescription`).
- Pruebas primero: sin autorizar no se ofrece la cámara; no existe ningún botón de galería; captura
  sin cara o con dos caras pide repetirla y los intentos no cambian; cerrar a mitad no llama a
  `submit`; bloqueado muestra el acceso a soporte y no el de enviar; alerta y aviso de saldo se ven a
  la vez si hay los dos motivos; pantallas sin overflow con el teclado y en tablet.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 002-T6 — Cambio de foto de perfil ☑ hecha 2026-12-21
- Objetivo: en "Editar perfil" de un conductor validado, aviso antes de confirmar la foto nueva y
  opción de desistir (RF-25); bloqueado durante una carrera o con un envío en revisión, con la razón
  (RF-29, RF-30); después de confirmar, ir a validar (RF-26); en su cuenta, la foto nueva marcada
  "Pendiente de aprobación" (RF-27). Un cliente que nunca fue conductor cambia su foto como hoy.
- RF: 25 a 27, 29, 30. CA: 13, 14.
- Archivos: modificar `lib/ui/account/view_models/edit_profile_view_model.dart`,
  `lib/ui/account/widgets/{edit_profile_screen,account_header}.dart` y sus pruebas.
- Pruebas primero: desistir no cambia la foto; en carrera no se puede elegir foto; un cliente sin
  estado de conductor no ve el aviso.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 002-T7 — Revisión del administrador ☑ hecha 2026-12-21
- Objetivo: `ui/admin_identity/`: lista de pendientes de la más antigua a la más reciente con cuántas
  hay (RF-15); revisión con foto propuesta, capturas, foto aprobada anterior, datos, vehículo, placa,
  intentos y motivos anteriores (RF-16, RF-17); aprobar; rechazar con tipo y motivo obligatorio
  (RF-19); desbloquear (RF-22); "ya se resolvió" (RF-24). Contador en los pendientes del inicio del
  administrador, acceso desde la ficha del conductor y alerta con la app abierta.
- RF: 15 a 19, 22 a 24. CA: 9 a 12.
- Archivos: crear `lib/ui/admin_identity/view_models/admin_identity_view_model.dart`,
  `lib/ui/admin_identity/widgets/{admin_identity_list_view,admin_identity_review_screen}.dart` y sus
  pruebas; modificar `lib/ui/admin_home/{view_models/admin_home_view_model,widgets/pending_list,widgets/admin_navigation}.dart`,
  `lib/data/services/notifications/support_alerts_service.dart`,
  `lib/routing/{app_routes,notification_tap_handler}.dart`, `lib/core/constants/rutas_app.dart`.
- Pruebas primero: rechazar sin motivo deshabilitado; con foto aprobada anterior se muestran las dos;
  error "ya se resolvió" cierra la revisión con el mensaje; la lista llega ordenada.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 002-T8 — Cierre: documentación y verificación completa ☑ hecha 2026-12-22
- Objetivo: ampliar el árbol "Ya migrado" de `AGENTS.md` (carpetas y archivos nuevos, y quitar los
  eliminados) y anotar en `MEMORY.md` el estado de 001 y 002 y los pasos manuales pendientes del
  usuario. Correr todas las verificaciones y dejar la lista de la prueba manual (sección 10 del plan
  conjunto) lista para el usuario.
- RF: — (cierre). CA: 001 CA-31 y 002 CA-22.
- Archivos: modificar `AGENTS.md`, `MEMORY.md`.
- Pruebas primero: ninguna nueva.
- Hecho cuando: `flutter analyze` limpio, `flutter test` en verde, `cd functions && npm test` y
  `npm run test:emulador` en verde, y `cd rules-tests && npm test` en verde.
