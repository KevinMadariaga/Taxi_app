# Tareas 001 — Comisión por carrera con saldo prepago
Plan: `specs/001-comision-por-carrera/plan.md` (conjunto con la 002). Orden global (plan, sección 9):
001-T1 → 001-T2 → 002-T1 → 001-T3 → 002-T2 → 001-T4 → 001-T5 → 001-T6 → 002-T3 → 001-T7 → 002-T4 →
001-T9 → 001-T8 → 002-T5 → 002-T6 → 002-T7 → 001-T10 → 002-T8 (001-T9 va antes que 001-T8: el
botón "Recargar" del inicio necesita la pantalla). Cambio del 2026-12-22: 001-T11 va al final, y
después 001-T12 → … → 001-T21 (plan, sección 14), en ese orden: primero servidor y reglas (T12 a
T15, van en la publicación única), después la app (T16 a T20) y el cierre (T21).

Para todas: primero las pruebas, una tarea por llamada, rama `dev`, sin publicar, sin commit y sin
escribir datos de producción. "Hecho cuando" incluye siempre `flutter analyze` limpio y `flutter test`
en verde. ⚠ = toca algo de "Pregunta antes" y necesita el permiso de la sección 8 del plan.

## 001-T1 — Condición y cobro en el servidor (lógica pura) ☑ hecha 2026-12-21
- Objetivo: `condicion_conductor.js` y `comisiones.js` del plan (sección 4), sin tocar `index.js`.
- RF: 2, 7 a 12, 16 a 18, 21, 44, 56, 68 (y 002 RF-1). CA: 2, 3, 4, 13, 14, 28 (lógica), 34 (RF-68).
- Archivos: crear `functions/condicion_conductor.js`, `functions/condicion_conductor.test.js`,
  `functions/comisiones.js`, `functions/comisiones.test.js`.
- Pruebas primero: comisión de $6.000 = $600, $6.550 = $655, $6.555 = $656; contraoferta de $8.000 =
  $800; `valorPactado` con `ajustePenalizacion.valorOriginal` (sube y baja) = $1.000; saldo exigido
  $2.000 vs $2.500; primera carrera sin saldo; carrera antes de `desde()` sin cobro ni primera gastada;
  comisión mayor que el saldo → $0 y $500 asumidos; RF-68 (pendiente completada resta y gasta la
  primera; cancelada no); `CASOS` exportado con todas las combinaciones de RF-2.
- Hecho cuando: `cd functions && npm test` en verde.

## 001-T2 — Wompi (lógica pura) ☑ hecha 2026-12-21
- Objetivo: `functions/wompi.js` (monto a pagar, firma, enlace, verificación de evento, base de la API,
  `resolverTransaccion`).
- RF: 24 a 30, 47, 49, 54, 61. CA: 16 (montos), 17, 19, 39 (lógica).
- Archivos: crear `functions/wompi.js`, `functions/wompi.test.js`.
- Pruebas primero: $10.000 → $11.200, $20.000 → $21.600 con 2,65 % + $700 + IVA (la de $50.000 se
  quitó el 2026-12-22; las cinco recargas nuevas las prueba 001-T11);
  firma con el ejemplo de la documentación (`sk8-438k4-xmxm392-sn2m` + `2490000` + `COP` + secreto →
  `37c84077…`); evento con firma válida e inválida (ejemplo de la documentación); aprobada que
  coincide → acreditar; monto o moneda distintos → `monto_distinto`; segunda aprobada con la misma
  referencia → `segunda_transaccion`; aprobada tras vencida → acreditar con `aprobada_tarde`;
  reversión → `revertida`; `prv_test_` → API de pruebas.
- Hecho cuando: `cd functions && npm test` en verde.

## 001-T3 ⚠ — Reglas de Firestore e índices ☑ hecha 2026-12-21
- Objetivo: la sección 3 del plan en `firestore.rules`, salvo Storage y las claves de foto (002-T2).
  Antes, confirmar la tabla de transiciones contra `trip_repository_firebase.dart`,
  `driver_trip_view_model.dart` y `git log -p` de los servicios de viaje (versiones publicadas), y
  anotar el resultado en el plan.
- RF: 16, 17, 34 a 37, 41, 63 a 66 (y 002 RF-2, RF-3, RF-33). CA: 1, 10, 11, 21, 22, 23, 24, 40, 42 (y
  002 CA-3, CA-4, CA-15).
- Archivos: modificar `firestore.rules`, `firestore.indexes.json`, `rules-tests/helpers.js`,
  `rules-tests/solicitudes.test.js`, `rules-tests/colecciones.test.js`; crear
  `rules-tests/comision_identidad.test.js`.
- Pruebas primero: sin `entradaEnVigor`, las pruebas actuales siguen pasando sin cambios; con
  `entradaEnVigor`: lectura de abiertas (validado con $0 sí; sin validar, en pausa, deshabilitado,
  cliente con rol de conductor no), presencia (igual, el saldo no cuenta), la app no puede asignar,
  ni cambiar `conductor`, ni agregar contraofertas, ni escribir las fechas de aceptación; tabla de
  transiciones y cancelaciones (CA-24); `conductores_estado`, `movimientos`, `decisiones`, `recargas`
  y `config` no se escriben desde la app y solo los lee el dueño o un administrador; crear `usuarios`
  con `membresia`, `membresiaVence` o `deshabilitado` se rechaza y con `servicioActivo: false` se
  permite; la tabla `CASOS` de `functions/condicion_conductor.js` contra `puedeRecibir`.
- Hecho cuando: `cd rules-tests && npm test` en verde.

## 001-T4 ⚠ — Asignación desde el servidor ☑ hecha 2026-12-21
- Objetivo: `asignacion.js` y las funciones invocables `aceptarSolicitud`, `enviarContraoferta` y
  `aceptarContraoferta` en `index.js` (plan, sección 4), con el modo de hoy fuera del modo nuevo.
- RF: 2, 17, 18, 19 (motivo y saldo exigido en el error), 37, 55, 56, 63, 68 (y 002 RF-3, RF-28). CA:
  11, 12, 34, 40.
- Archivos: crear `functions/asignacion.js`, `functions/asignacion.test.js`,
  `functions/asignacion.emulador.js`; modificar `functions/index.js`, `functions/package.json` (solo
  el script `test:emulador`).
- Pruebas primero: valor visto distinto → `valor_cambio` con el valor nuevo; sin saldo → `saldo` con
  `saldoExigido`; con otra carrera activa → `carrera_activa`; contraoferta retirada → `no_disponible`;
  la copia del conductor lleva `fotoAprobadaUrl` y nunca la de `usuarios`; fuera del modo nuevo, la
  regla de membresía de hoy; en el emulador, dos aceptaciones simultáneas del mismo conductor (dos
  solicitudes, y una propia más una contraoferta aceptada) dejan una sola asignada.
- Hecho cuando: `cd functions && npm test` en verde y `npm run test:emulador` en verde (a mano).

## 001-T5 ⚠ — Cobro al completar, copias, presencia y entrada en vigor ☑ hecha 2026-12-21
- Objetivo: cobro en `onSolicitudEstadoChangeConductor`; `onSancionCambiada`; la parte de
  `deshabilitado` de `onUsuarioConductorCambiado` (la de la foto es 002-T3);
  `onConductorEstadoCambiado` (borra la presencia); filtro de `repartirSolicitud`; `ajustarSaldo`;
  `activarEntradaEnVigor` (con el borrado único de presencias, D-9).
- RF: 2, 7 a 13, 15 (datos del movimiento), 16, 33, 41, 44, 64, 65, 66. CA: 5, 7, 8, 14, 26, 38, 41.
- Archivos: modificar `functions/index.js`, `functions/comisiones.js` y su prueba si hace falta.
- Pruebas primero (en los módulos puros): cobro repetido = un solo movimiento; carrera sin
  `carreraActiva` o anterior a la entrada en vigor = sin cobro; ajuste sin motivo o de un no
  administrador = error; ajuste que deja negativo → $0; quién debe salir del reparto y de la presencia.
- Hecho cuando: `cd functions && npm test` en verde.

## 001-T6 ⚠ — Recargas con Wompi y tarea programada ☑ hecha 2026-12-21 (los 5 puntos de Wompi siguen sin comprobar: plan, sección 5)
- Objetivo: `cotizarRecargas`, `crearRecarga`, `wompiEventos`, `wompiRegreso` y `tareasCada30Min`
  (reemplaza y elimina el export `expirarMembresiasVencidas`); apagar `onMembresiaActivada` y
  `recordarMembresias` en modo nuevo; texto "Nuevo conductor por validar" en
  `onSolicitudActivacionConductor` (D3). Comprobar en el ambiente de pruebas los 5 puntos de la
  sección 5 del plan y anotar el resultado ahí. Requiere el paso manual 1 del plan (regla de las
  tiendas) resuelto.
- RF: 24 a 30, 47 a 54, 57, 61, 62. CA: 16 a 20, 33, 35, 36, 39.
- Archivos: modificar `functions/index.js`, `functions/wompi.js` y su prueba, `functions/membresias.js`
  y su prueba.
- Pruebas primero: recarga de un conductor sin activar o deshabilitado se rechaza; de una cuenta
  eliminada queda `cuenta_eliminada`; pendiente a las 72 h → `vencida`; la tarea liquida una
  `carreraActiva` completada y a las 72 h la marca `porRevisar`; `onMembresiaActivada` no avisa en
  modo nuevo; ningún secreto escrito en el código (`grep` de `prv_`, `test_integrity`, `test_events`).
- Hecho cuando: `cd functions && npm test` en verde.

## 001-T7 — Datos de la app: estado del conductor y saldo ☑ hecha 2026-12-21
- Objetivo: modelos `DriverStatus`, `WalletMovement`, `Recharge`; services `driver_status` y `wallet`;
  repositorios y falsos; registro en `config/dependencies.dart`. Solo agrega: no cambia pantallas.
- RF: 2, 4, 15, 22, 24, 25, 31, 47, 61 (lado app). CA: 21 (lectura).
- Archivos: crear `lib/domain/models/{driver_status,wallet_movement,recharge}.dart`,
  `lib/data/services/driver_status/driver_status_firestore_service.dart`,
  `lib/data/services/wallet/wallet_service.dart`,
  `lib/data/repositories/driver_status/driver_status_repository{,_firebase}.dart`,
  `lib/data/repositories/wallet/wallet_repository{,_firebase}.dart`,
  `testing/fakes/fake_{driver_status,wallet}_repository.dart` y sus pruebas en `test/`; modificar
  `lib/config/dependencies.dart`.
- Pruebas primero: `DriverStatus` desde un documento vacío = sin validar y no puede recibir; validado
  con $0 puede recibir; `requiredBalance(25000)` = 2.500; primera carrera pendiente; aviso bajo con
  $1.999 y no en la primera carrera; lectura de movimientos y recargas con `fake_cloud_firestore`;
  errores de las funciones invocables → `Result.error` con mensaje en español.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde (incluido
  `test/arquitectura_capas_test.dart`).

## 001-T8 ⚠ — Aceptar y contraofertar en la app ☑ hecha 2026-12-21
- Objetivo: `accept`, `sendCounteroffer` y `acceptOffer` llaman a las funciones invocables; nuevas
  excepciones; `trip_repository_firebase` deja de copiar la foto; inicio del conductor: publica
  presencia solo si `canReceive`, aviso fijo de saldo bajo (RF-22), diálogo "Recarga saldo para
  aceptar nuevas solicitudes" con el monto y "Recargar" (RF-19), aviso de primera carrera antes de
  aceptar (RF-58), aviso al completarla (RF-59), valor nuevo si cambió (RF-55); quitar la membresía
  del inicio; error claro al cliente si la contraoferta ya no se puede aceptar. "Recargar" abre la
  pantalla de 001-T9, que va antes en el orden global.
- RF: 3, 16 a 19, 22, 23, 55, 58, 59. CA: 6, 10, 12, 15, 34.
- Archivos: modificar `lib/data/services/trip_request/{driver_request,trip_request}_firestore_service.dart`,
  `lib/data/repositories/trip_request/trip_request_repository{,_firebase}.dart`,
  `lib/data/repositories/trip/trip_repository_firebase.dart`,
  `lib/domain/models/driver_request_exceptions.dart`,
  `lib/ui/driver_home/view_models/driver_home_view_model.dart`,
  `lib/ui/driver_home/widgets/{driver_home_screen,driver_home_navigation,driver_home_dialogs,request_preview_card,counteroffer_sheet}.dart`,
  `lib/ui/trip_search/view_models/trip_search_view_model.dart`,
  `testing/fakes/fake_trip_request_repository.dart`, `lib/core/constants/rutas_app.dart`,
  `lib/routing/app_routes.dart` y las pruebas de `test/ui/driver_home/` y `test/ui/trip_search/`.
- Pruebas primero: con saldo insuficiente se ve exactamente "Recarga saldo para aceptar nuevas
  solicitudes" y el monto; con valor cambiado se ve el nuevo y no se asigna; primera carrera muestra
  el aviso antes de aceptar; sin `canReceive` no se publica la presencia; el aviso de saldo bajo no
  dice que dejará de recibir; pantallas sin overflow en pequeño, grande y tablet.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 001-T9 — Pantalla de saldo y recarga ☑ hecha 2026-12-21
- Objetivo: `ui/driver_wallet/` (saldo, explicación del mínimo, las recargas con el desglose del
  servidor (desde el 2026-12-22, cinco en lista compacta: 001-T11), "El saldo solo paga comisiones y no se retira", pago en proceso con advertencia antes de
  otro, movimientos); abrir el pago en el navegador (`ExternalAppsRepository`); al volver, estado del
  servidor; tarjeta de saldo en Cuenta en lugar de la de membresía; comisión en el resumen del viaje
  (RF-15); advertencia de saldo al eliminar la cuenta (RF-38); toque del aviso `recarga_acreditada`.
  Requiere el paso manual 1 del plan resuelto.
- RF: 6, 15, 23, 25, 27, 28, 31, 38, 48, 50, 60, 61. CA: 6, 15, 16, 18, 25, 27, 29, 36.
- Archivos: crear `lib/ui/driver_wallet/view_models/driver_wallet_view_model.dart`,
  `lib/ui/driver_wallet/widgets/{driver_wallet_screen,wallet_movement_tile}.dart` y sus pruebas;
  modificar `lib/routing/{app_routes,notification_tap_handler}.dart`, `lib/core/constants/rutas_app.dart`,
  `lib/core/utils/notificacion_clave.dart`, `lib/data/services/notifications/push_service.dart`,
  `lib/ui/account/view_models/{account,delete_account}_view_model.dart`,
  `lib/ui/account/widgets/{account_screen,account_navigation,delete_account_screen}.dart`,
  `lib/ui/trip_summary/view_models/trip_summary_view_model.dart`,
  `lib/ui/trip_summary/widgets/trip_summary_screen.dart` y sus pruebas.
- Pruebas primero: desglose "Saldo $10.000 + costo de transacción $1.200 = $11.200" con la cotización
  falsa; aviso de no retirable visible antes de pagar; con un pago pendiente, advertencia antes de
  otro; volver de Wompi no cambia el saldo mostrado; eliminar la cuenta con $5.000 muestra la
  advertencia; resumen con "Comisión 10 % de $6.000: $600. Saldo: $9.400".
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 001-T10 ⚠ — Panel del administrador y retiro de la membresía ☑ hecha 2026-12-21
- Objetivo: ficha del conductor con saldo, movimientos, recargas con marcas, "puede recibir" y "puede
  aceptar", y ajuste con motivo; pendientes "Pagos por revisar" y "Cobros por revisar"; botón
  "Activar comisión" con doble confirmación en Ajustes del administrador; mover `payment_tile.dart`;
  eliminar las pantallas y el código de membresía de la sección 7 del plan; textos de registro y
  preguntas frecuentes sin membresía.
- RF: 3, 32, 33, 41, 45, 46, 57, 64. CA: 1 (sin membresía en pantallas), 22, 26, 37, 38.
- Archivos: los de "Se MUEVEN" y "Se ELIMINAN" de la sección 7 del plan; crear
  `lib/ui/admin_driver/widgets/driver_account_section.dart`,
  `lib/ui/admin_settings/view_models/admin_settings_view_model.dart`; modificar los de `admin_home`,
  `admin_users`, `admin_driver`, `admin_settings`, `account` (header), `driver_registration`,
  `support/faqs.dart`, `ui/core/membership_text.dart`, los services y repositorios de `user`,
  `managed_user`, `membership`, `trip_alerts`, `profile_image_storage_service.dart`, los modelos
  `driver_profile`, `managed_user`, `account_profile`, y las pruebas y falsos que los usan.
- Pruebas primero: la ficha muestra lo mismo que `FakeWalletRepository`; ajuste sin motivo
  deshabilita el botón; activar exige las dos confirmaciones; los pagos de membresía siguen en la
  ficha; `grep -ri "membres" lib/ui` solo encuentra los pagos de membresía del historial.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 001-T11 — Recargas de $2.000 a $20.000 en lista compacta (cambio del 2026-12-22) ☑ hecha 2026-12-22
- Objetivo: el servidor ofrece y acepta solo $2.000, $5.000, $10.000, $15.000 y $20.000 (rechaza
  $50.000); "Mi saldo" las muestra en una lista compacta "$X · pagas $Z", con $10.000 elegida al
  abrir (D-13) y el desglose de la elegida solo junto a "Pagar". Plan, sección 13.
- RF: 24, 61, 69. CA: 16, 44.
- Archivos: modificar `functions/wompi.js`, `functions/wompi.test.js`, `functions/index.js` (solo
  comentarios), `testing/fakes/fake_wallet_repository.dart`,
  `test/data/services/wallet/wallet_service_test.dart`,
  `lib/data/services/wallet/wallet_service.dart` (solo comentario),
  `lib/ui/driver_wallet/view_models/driver_wallet_view_model.dart`,
  `lib/ui/driver_wallet/widgets/driver_wallet_screen.dart`,
  `test/ui/driver_wallet/view_models/driver_wallet_view_model_test.dart`,
  `test/ui/driver_wallet/widgets/driver_wallet_screen_test.dart`.
- Pruebas primero:
  - functions: `RECARGAS` = las 5; montos 3.000 / 6.100 / 11.200 / 16.400 / 21.600; `cotizar` da 5
    filas; las 5 cubren el costo de Wompi; `nuevaRecarga` con `50000` → `invalid-argument` y no
    devuelve datos; `15000` ya no está entre los valores inválidos (se usa `25000`).
  - ViewModel: al cargar queda $10.000; si la cotización no la trae, la primera; `select(5000)` →
    `selected.amountToPay` = 6.100.
  - Pantalla (en `screenVariants`: 320×568 con letra 1,6, 390×844 claro y oscuro, tablet): las 5
    filas "$2.000 · pagas $3.000" … "$20.000 · pagas $21.600" sin overflow ni texto cortado; un solo
    desglose, "Saldo $10.000 + costo de transacción $1.200 = $11.200", y "Pagar $11.200"; en 390×844
    las 5 filas visibles sin desplazar (CA-44 no exige el botón); tocar "$5.000 · pagas $6.100" cambia el desglose
    y el botón a $6.100 y pagar crea la recarga de 5000; ningún texto con $50.000; el aviso de no
    retirable sigue antes del botón; ninguna palabra de `_forbidden`.
- Hecho cuando: `cd functions && npm test`, `flutter analyze` limpio, `flutter test`,
  `cd rules-tests && npm test` (sin cambios) y `npm run test:emulador` (a mano, sin cambios), las 5
  en verde. Publicar: funciones antes que la app (plan, sección 13); no lo hace la tarea.

---
## Cambio del 2026-12-22: validación previa, aceptar exige validación, Terminar membresías y aviso de actualización
Plan, sección 14. Specs aprobadas el 2026-12-22. Las decisiones D-7b, D-9b, D-10b y D-14 a D-24
están en 14.1. T16 a T20 no empiezan hasta que el usuario responda las preguntas 1 y 3 de 14.9
(Remote Config y color crema); T14 necesita la respuesta 2 (`pruebas`) y la 4 (paso manual).

## 001-T12 — Condición y asignación en la fase previa (servidor) ☑ hecha 2026-12-22
- Objetivo: D-14, D-15 y D-16. Fuera del modo nuevo, las tres funciones exigen identidad validada,
  no deshabilitado (copia o `usuarios`), sin pausa (copia o `sanciones_conductores`), solicitud
  abierta, valor visto (al aceptar) y sin otra carrera activa, sin saldo; escriben `carreraActiva`
  con `previa: true`; el rechazo por identidad trae `motivo: 'identidad'` y el estado. Se borran
  `revisarMembresia` y `MENSAJES.membresia`.
- RF: 001 RF-41, RF-55, RF-56, RF-71 (funciones); 002 RF-3, RF-46, RF-48 (rechazo). CA: 001 CA-34,
  CA-45, CA-47 (funciones); 002 CA-25, CA-29 (funciones).
- Archivos: `functions/condicion_conductor.js`, `functions/condicion_conductor.test.js`,
  `functions/asignacion.js`, `functions/asignacion.test.js`, `functions/comisiones.js` y su prueba
  (solo `cobroVencido` con `previa`), `functions/asignacion.emulador.js` (caso de la fase previa),
  `functions/index.js` (solo el comentario de 3058-3065).
- Pruebas primero: sin `entradaEnVigor` ni grupo de prueba, con saldo $0 y membresía vencida, un
  validado acepta, contraoferta y su contraoferta se acepta; sin documento, sin validar, en revisión,
  rechazado y bloqueado se rechazan con `motivo: 'identidad'` y su estado (`sin_validar` si no hay
  documento), con o sin membresía vigente; deshabilitado solo en `usuarios` (sin copia) y pausa solo
  en `sanciones_conductores` → `no_habilitado`; valor cambiado → `valor_cambio`; otra carrera activa
  → `carrera_activa`; cliente que acepta la oferta de un no validado → `no_disponible`; ningún
  rechazo con `membresia`; la asignación deja `carreraActiva.previa: true`, y liquidarla al
  completar no cobra ni gasta la primera, también si se completa tras la entrada en vigor;
  `puedeAceptar` con una pendiente `previa` completada no resta comisión; `CASOS` con motivo
  `identidad` y columna `previa`. Emulador: dos aceptaciones simultáneas en la fase previa dejan una.
- Hecho cuando: `cd functions && npm test` en verde y `npm run test:emulador` en verde (a mano).

## 001-T13 — Fin de la membresía y funciones de membresía (servidor) ☑ hecha 2026-12-22
- Objetivo: `membresiaTerminada(config, ahora)` (D-10b); `membresias.js` y sus usos en `index.js`
  (tarea programada, `onMembresiaActivada`, `recordarMembresias`, aviso del comprobante) apagados
  desde el fin de la membresía; invocable `terminarMembresias` (D-19); `activarEntradaEnVigor` quita
  solo las presencias de quien no cumple el nivel de recibir (D-9b, `presenciasAQuitar` en lugar de
  `presenciaAnterior`).
- RF: 001 RF-34, RF-46, RF-57, RF-64, RF-65, RF-72. CA: 001 CA-26 (funciones), CA-41, CA-47
  (funciones de membresía), CA-52 (funciones); 002 CA-26 (funciones).
- Archivos: `functions/condicion_conductor.js` y su prueba, `functions/membresias.js`,
  `functions/membresias.test.js`, `functions/comisiones.js`, `functions/comisiones.test.js`,
  `functions/index.js`.
- Pruebas primero (en los módulos puros): `membresiaTerminada` con solo `finMembresia`, solo
  `entradaEnVigor`, los dos, ninguno y fecha futura; con fin de la membresía no se vence, no se
  avisa "¡Membresía activada!", no hay recordatorio y no hay aviso de comprobante; antes, todo como
  hoy (y el grupo de prueba desde su fecha, como hoy); `presenciasAQuitar` con tres presencias
  anteriores al instante (validado, en revisión, sin documento) quita las dos últimas y conserva la
  del validado; también quita deshabilitado y en pausa. `terminarMembresias`: la decisión de D-19
  como función pura (`decidirFinMembresia(config)` → escribir / ya terminada / terminada por
  comisión), y en `index.js` solo un administrador (`exigirAdmin`).
- Hecho cuando: `cd functions && npm test` en verde.

## 001-T14 — Recargas, aviso de identidad, reparto y copia del grupo de prueba (servidor) ☑ hecha 2026-12-22
- Objetivo: `crearRecarga` rechaza fuera del modo nuevo (`fase_previa`) sin crear nada; aviso
  `identidad_aprobada` con el texto de la fase previa; `repartirSolicitud` deja fuera a
  `usuarios.deshabilitado == true` (D-17); disparador `onConfigComisionEscrita` que copia `pruebas`
  a `conductores_estado/{uid}.pruebaDesde` (D-18), o lo que el usuario decida en las preguntas 2 y 4
  de 14.9.
- RF: 001 RF-54, RF-70 (servidor); 002 RF-18, RF-46, RF-47 (aviso push). CA: 001 CA-46 (funciones),
  CA-55 (dato); 002 CA-25, CA-28 (aviso).
- Archivos: `functions/wompi.js` y `functions/wompi.test.js` (`puedeRecargar` con el modo),
  `functions/identidad.js`, `functions/identidad.test.js`, `functions/index.js`; para la copia, una
  función pura `cambiosPruebas(antes, despues)` en `functions/condicion_conductor.js` y su prueba.
- Pruebas primero: `puedeRecargar` de un validado sin modo nuevo → falso con `fase_previa`; del grupo
  de prueba desde su fecha → verdadero; `aviso('identidad_aprobada', { previa: true })` = "Un
  administrador aprobó tus fotos. Ya puedes aceptar solicitudes." y sin `previa` el de hoy; ningún
  aviso dice membresía, comisión, saldo ni pagos; `cambiosPruebas` con uid añadido, cambiado y
  quitado (fecha, otra fecha, borrar el campo) y sin cambios (nada que escribir).
- Hecho cuando: `cd functions && npm test` en verde.

## 001-T15 ⚠ (permiso dado en la spec) — Reglas de la rama vieja desde el fin de la membresía ☑ hecha 2026-12-22
- Objetivo: 14.3 del plan. `comision()` leído una vez y pasado como parámetro; sin fin de la
  membresía, exactamente lo de hoy; desde `finMembresia` o `entradaEnVigor`, D-7b. Antes de
  escribir, confirmar con `git log -p` qué claves escribe el cliente viejo al aceptar una
  contraoferta (versiones 1.0.7 a 1.0.12) y anotarlo en 14.3.
- RF: 001 RF-37 (solo asignación), RF-71, RF-72; 002 RF-3, RF-4, RF-44, RF-46. CA: 001 CA-23
  (`finMembresia`), CA-47 (reglas), CA-52 (reglas); 002 CA-19, CA-29 (reglas), CA-31, CA-33.
- Archivos: `firestore.rules`, `rules-tests/helpers.js`, `rules-tests/comision_identidad.test.js`,
  `rules-tests/solicitudes.test.js` (solo si una prueba de hoy depende del número de lecturas).
- Pruebas primero: las de 14.3, incluido el peor caso de cada fila de la tabla de lecturas
  (permitido en el emulador); las pruebas actuales sin `finMembresia` pasan sin cambios.
- Hecho cuando: `cd rules-tests && npm test` en verde.
- ☑ Ajuste 2026-12-22 (decisión 4, "Sí, cerrarlo"): desde el fin de la membresía el dueño no
  agrega ni cambia contraofertas (`duenoSinInventarOfertas` en `trasFinDeMembresia`): solo borra
  entradas de `contraofertas`; en la legacy no pone `conductor`, ni `valor` salvo `null`, ni
  vuelve a `pendiente_cliente`. Rechazar, cambiar la oferta y aceptar la vigente, como hoy.
  Sin `get()` nuevos. rules-tests 369/369.

## 001-T16 — Datos de la app: fase, fin de la membresía y rechazo por identidad ☑ hecha 2026-12-22
- Objetivo: `CommissionProgram` sin `testers`, con `membershipEndedAt`/`membershipOver`;
  `DriverStatus.testerSince`; `activeFor(status, now)` y `nextChange(status, now)`;
  `IdentityRequiredException(IdentityState?)`; `assignmentError` con `identidad` y `fase_previa`;
  `DriverStatusRepository.terminateMemberships()`; falsos. Sin cambios de pantalla salvo
  `admin_driver_view_model.dart` (firma nueva de `activeFor`).
- RF: 001 RF-70, RF-72 (datos); 002 RF-48 (rechazo). CA: 001 CA-55 (lógica); 002 CA-32 (traducción).
- Archivos: `lib/domain/models/{driver_status,driver_request_exceptions}.dart`,
  `lib/data/services/driver_status/driver_status_firestore_service.dart`,
  `lib/data/repositories/driver_status/driver_status_repository{,_firebase}.dart`,
  `lib/data/services/trip_request/driver_request_firestore_service.dart`,
  `testing/fakes/{fake_driver_status,fake_trip_request}_repository.dart`,
  `lib/ui/admin_driver/view_models/admin_driver_view_model.dart` y las pruebas de
  `test/domain/models/`, `test/data/services/driver_status/`, `test/data/services/trip_request/`.
- Pruebas primero: `watchProgram` no expone `pruebas` y lee `finMembresia`; `activeFor` con
  entrada en vigor pasada, con `testerSince` pasado, futuro y ausente; `nextChange` da la fecha
  futura más cercana o `null`; `membershipOver` con fin o con entrada en vigor; `assignmentError`
  con `{motivo: 'identidad', identidad: 'en_revision'}` → `IdentityRequiredException(inReview)`, sin
  `identidad` → estado `null`, con `fase_previa` → `AppException` con el mensaje del servidor.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 001-T17 — Inicio del conductor: sin membresía y diálogo de RF-48 ☑ hecha 2026-12-22
- Objetivo: 14.4 "Inicio del conductor" y "Membresía muerta en la app".
- RF: 001 RF-3, RF-41, RF-70, RF-71 (app); 002 RF-6, RF-46, RF-48. CA: 001 CA-45, CA-55 (inicio);
  002 CA-25, CA-27, CA-30, CA-32.
- Archivos: `lib/ui/driver_home/view_models/driver_home_view_model.dart`,
  `lib/ui/driver_home/widgets/{driver_home_screen,driver_home_dialogs}.dart`,
  `lib/domain/models/driver_profile.dart`, `lib/data/services/user/user_firestore_service.dart`,
  `testing/fakes/fake_user_repository.dart` (si usa la membresía), `test/ui/driver_home/**`,
  `test/data/services/user/driver_user_firestore_service_test.dart`,
  `test/data/services/membership/membership_firestore_service_test.dart`.
- Pruebas primero: conectado sin membresía y sin validar publica presencia y recibe en la fase
  previa; deshabilitado o en pausa no publica; con la comisión, solo si `canReceive`; la alerta sale
  en la fase previa; tocar Aceptar o Contraofertar en cada estado (sin validar, rechazada, en
  revisión, bloqueada) muestra el diálogo con el título, el texto y los botones de RF-48 de su fase
  y no llama al servidor ni abre la hoja; los botones van a `validarIdentidad` o `soporteChat` y
  "Ahora no"/"Entendido" dejan la solicitud; sin estado conocido llama al servidor; rechazo del
  servidor con estado → su diálogo, sin estado → el genérico; un tester con fecha futura pasa al modo
  comisión al llegar la fecha (`fakeAsync`); el diálogo sin overflow en 320×568 con letra 1,6,
  tablet, claro y oscuro; `grep -rn "hasMembership\|membershipActive" lib test testing` vacío.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 001-T18 — Textos por fase y "Mi saldo" oculto en la fase previa ☑ hecha 2026-12-22
- Objetivo: 14.4 "Textos por fase" (D-20) y "Mi saldo oculto".
- RF: 001 RF-70; 002 RF-6, RF-25, RF-26, RF-47. CA: 001 CA-46 (app); 002 CA-27, CA-28.
- Archivos: `lib/ui/identity_validation/view_models/identity_validation_view_model.dart`,
  `lib/ui/identity_validation/widgets/{identity_validation_screen,identity_status_banner}.dart`,
  `lib/ui/account/view_models/{account,edit_profile}_view_model.dart`,
  `lib/ui/account/widgets/{account_screen,edit_profile_screen}.dart`,
  `lib/ui/admin_identity/view_models/admin_identity_view_model.dart`,
  `lib/ui/admin_identity/widgets/admin_identity_review_screen.dart`,
  `lib/ui/driver_registration/widgets/driver_registration_screen.dart`,
  `lib/ui/support/widgets/faqs.dart` y sus pruebas en `test/ui/{identity_validation,account,admin_identity,driver_registration,support}/`.
- Pruebas primero: en la fase previa cada texto es exactamente el de la tabla de RF-47; desde la
  entrada en vigor, el de hoy; ninguno dice "no recibes" en la fase previa ni menciona membresía,
  comisión, saldo o pagos; en la fase previa la cuenta del conductor no muestra "Mi saldo" ni su
  aviso, y sí al pasar al modo comisión sin reiniciar; registro y ayuda con el texto único.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.
- Nota: fuera de la lista, autorizados por el usuario el 2026-12-22:
  `lib/ui/driver_home/widgets/driver_home_screen.dart` (pasa `commissionMode` a la alerta) y
  `test/ui/driver_home/widgets/driver_home_screen_test.dart` (título de RF-47 en la fase previa).
  También autorizado: la respuesta de "¿Qué hago si no recibo solicitudes?" ya no exige la identidad
  para recibir.

## 001-T19 — "Terminar membresías" y texto de "Activar comisión" en el panel ☑ hecha 2026-12-22
- Objetivo: 14.4 "Administrador".
- RF: 001 RF-64, RF-72. CA: 001 CA-45 (texto de RF-64), CA-52 (panel).
- Archivos: `lib/ui/admin_settings/view_models/admin_settings_view_model.dart`,
  `lib/ui/admin_settings/widgets/admin_settings_screen.dart` y sus pruebas en `test/ui/admin/`.
- Pruebas primero: fila antes con el texto de RF-72; "Continuar" con estilo principal y el botón
  final de la segunda con `dangerButtonStyle`; cancelar en cualquiera no llama a
  `terminateMemberships`; tras confirmar, "Membresías terminadas" y la fila con "Desde el {fecha},
  {hora}"; con entrada en vigor el botón no aparece y la fila dice "Terminaron al activar la
  comisión"; error → "No se terminaron" con el motivo; la confirmación de "Activar comisión" lleva
  la frase de RF-64 solo sin fin de la membresía; sin overflow en pequeño con letra 1,6, tablet,
  claro y oscuro.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.
- Autorizado fuera de la lista (2026-12-22, "Sí, los dos"): `lib/widgets/confirmar_dialog.dart`
  (ícono, título y mensaje se desplazan; los botones quedan a la vista: a 320×568 con letra 1,6 se
  desbordaba) y `test/ui/no_membership_text_test.dart` (excluye `lib/ui/admin_settings/` por RF-72).

## 001-T20 ⚠ (legacy de `core/`, preguntas 1 y 3 de 14.9) — Pantalla de actualización (diseño C) ☑ hecha 2026-12-22
- Objetivo: 14.4 "Actualización" y D-21 a D-23: pantalla completa obligatoria que no se cierra,
  tarjeta opcional, textos de `update_title`/`update_message` con los por defecto, color crema con
  nombre, "Versión {nueva} · Tu versión {instalada}".
- RF: 001 RF-73 a RF-77. CA: 001 CA-48 a CA-51 (CA-48, CA-53 y CA-54 se completan a mano).
- Archivos: crear `lib/ui/app_update/widgets/mandatory_update_screen.dart` y
  `test/ui/app_update/{mandatory_update_screen_test,update_available_dialog_test}.dart`; modificar
  `lib/domain/models/app_update.dart`, `lib/data/services/app_update/app_update_service.dart`,
  `lib/core/services/app_remote_config_service.dart` (o lo que decida la pregunta 1),
  `lib/core/app_colores.dart`, `lib/core/theme/app_palette.dart`, `lib/config/dependencies.dart`,
  `lib/ui/app_update/view_models/app_update_view_model.dart`,
  `lib/ui/app_update/widgets/{app_update_gate,update_available_dialog}.dart`,
  `lib/ui/splash/widgets/splash_screen.dart`, `testing/fakes/fake_app_update_repository.dart` y las
  pruebas de `test/data/services/app_update/`, `test/ui/splash/`, `test/domain/models/`.
- Pruebas primero: título y texto con las claves puestas, ausentes, vacías y solo espacios (en las
  dos); "Versión 1.0.14 · Tu versión 1.0.13", con `latest_version` si no hay tienda y "Tu versión
  1.0.13" sin ninguna; sin texto rojo ni "(mínimo"; la obligatoria no se cierra con atrás (`PopScope`)
  y sigue al tocar "Actualizar" (abre la tienda y se queda); el gate no la abre dos veces y no espera
  30 min si es obligatoria; la opcional con "Más tarde" a la izquierda y "Actualizar" a la derecha,
  se cierra con atrás y tocando fuera; un texto largo se desplaza sin overflow en 320×568 con letra
  1,6, tablet, claro y oscuro; la barra de estado del color del fondo.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## 001-T21 — Cierre: documentación y verificación completa ☑ hecha 2026-12-22
- Objetivo: `AGENTS.md` (árbol: `mandatory_update_screen.dart`), `MEMORY.md` (estado, el paso de
  `pruebas` tras publicar y los pasos 1 a 8 de 14.8), revisar `review-notes.md` contra la fase
  previa; dejar la lista de prueba manual de 14.6.
- RF: —. CA: 001 CA-31; 002 CA-22.
- Archivos: `AGENTS.md`, `MEMORY.md`, `specs/001-comision-por-carrera/review-notes.md` (solo si algo
  dejó de ser cierto).
- Pruebas primero: ninguna nueva.
- Hecho cuando: `flutter analyze` limpio, `flutter test`, `cd functions && npm test`,
  `npm run test:emulador` (a mano) y `cd rules-tests && npm test` en verde.

## 001-T22 — Arreglos del aviso de actualización tras /code-review ☑ hecha 2026-12-22
Tarea nueva, aprobada por el usuario tras /code-review (2026-12-22), con permiso para tocar
app_update, splash e inicio del conductor.
- RF: 001 RF-74. Pruebas primero en los 5 puntos.
1. Con la obligatoria encima el conductor se desconecta: `DriverHomeViewModel.suspendForUpdate()`
   (como "Desconectar": quita la presencia, cancela solicitudes y no vuelve a recibir en la
   sesión); lo llama `driver_home_screen.dart` al escuchar `mandatoryUpdate`.
2. Atrás predictivo (Android 14+): con la obligatoria, las rutas de debajo usan una transición sin
   ese gesto (`MandatoryUpdateOverlay`) y el observador toma el gesto
   (`handleStartBackGesture`). Las páginas de debajo no pierden su estado.
3. Red lenta: Remote Config espera el fetch como mucho 3 s y usa el valor guardado; la tienda
   tiene 4 s y corre a la vez. La obligatoria sale sin tienda (con `latest_version` o sin versión).
   El límite de 6 s del splash queda como red de seguridad.
4. Una revisión que no respondió (sin red o sin tienda) no bloquea 30 min:
   `AppUpdateRepository.check()` devuelve `Result` y solo un `Ok` guarda la hora.
5. El gate revisa al volver solo si antes hubo `paused`: inactive→resumed no revisa.
