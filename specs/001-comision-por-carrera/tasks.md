# Tareas 001 — Comisión por carrera con saldo prepago
Plan: `specs/001-comision-por-carrera/plan.md` (conjunto con la 002). Orden global (plan, sección 9):
001-T1 → 001-T2 → 002-T1 → 001-T3 → 002-T2 → 001-T4 → 001-T5 → 001-T6 → 002-T3 → 001-T7 → 002-T4 →
001-T9 → 001-T8 → 002-T5 → 002-T6 → 002-T7 → 001-T10 → 002-T8 (001-T9 va antes que 001-T8: el
botón "Recargar" del inicio necesita la pantalla). Cambio del 2026-12-22: 001-T11 va al final.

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
