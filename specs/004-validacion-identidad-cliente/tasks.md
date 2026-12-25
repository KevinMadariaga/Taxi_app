# Tareas 004 — Validación de identidad del cliente y tarjeta de propiedad
Plan: `specs/004-validacion-identidad-cliente/plan.md` (reescrito 2026-12-23). Orden: T1 → T10
(borrado de la limpieza; servidor con sus pruebas; data; UI del cliente, del conductor y del
administrador; cierre). Cambio del 2026-12-24 (respuesta 31, plan sección 17): T11 → T15.

Para todas: primero las pruebas, una tarea por llamada, rama `dev`, sin publicar, sin commit y sin
escribir datos de producción. "Hecho cuando" incluye siempre `flutter analyze` limpio (los 3 avisos de
siempre) y `flutter test` en verde, más `cd functions && npm test` (y `npm run test:emulador` si se
toca `index.js` o `asignacion.js`) y `cd rules-tests && npm test` si la tarea los toca. Capas: solo
`data/services` importa Firebase y plugins; acciones que escriben = `Command` con `Result`; un
repositorio por recurso. UI: Reglas de pantallas y Estándar visual de `AGENTS.md`. Antes de usar una
API de Flutter o de un paquete: versión en `pubspec.lock` y Context7.
⚠ = permiso de la sección 10 del plan: **autorizado 2026-12-23** (al aprobar la spec).

## Historial: hechas con el plan anterior (2026-12-22 y 2026-12-23)
Sin commit, en `dev`. No se rehacen; las tareas nuevas las ajustan según la tabla de la sección 2 del
plan. Suites al cerrar T6: functions 261, emulador 30, rules-tests 394, flutter 1386.
| Vieja | Qué hizo | Dónde sigue |
|---|---|---|
| T1 ✅ | `puedeRecibir`/`puedeAceptar` con `activadoEn`, motivo `identidad`, `CASOS`; `puedeRecargar` con `activadoEn` | igual; la tarjeta, en T2 nueva |
| T2 ✅ | `identidad.js` (rol, mayoría, decisión con rol y activación, avisos), `registro_conductor.js`, `membresias.js` | `criterioLimpieza` se borra en T1; lo demás se amplía en T2 |
| T3 ✅ | disparador ampliado, `cambiarExigenciaClientes`, `quitarConductor`, `registroDecidir`, `revisarActivaciones`, adaptación de `identidad*`, pruebas de emulador | `revisarActivaciones` se borra en T1; lo demás se amplía en T3 |
| T4 ✅ | `firestore.rules` (`puedePedir`, `rutaPermitida`, `activadoEn`), índice de `registro.pendiente`, `rules-tests/identidad_clientes.test.js` | igual; la tarjeta, en T4 nueva |
| T5 ✅ | crear la solicitud en transacción, `TripNeedsIdentity`, `findActive(onTripOnly)`, línea provisional en `confirm_trip_submit_bar.dart` | igual; la línea provisional la sustituye T6 |
| T6 ✅ | `driver_status.dart`, `identity_review.dart`, servicios y repositorios de `identity` y `driver_status`, `removeDriver` por la función, `support_alerts_service`, fakes, mínimos en `admin_identity/` | la limpieza se borra en T1; la tarjeta, en T5; `admin_identity/`, en T9 |

## T1 ⚠ ✅ — Borrar el código de la limpieza
- Autorizado 2026-12-23 (respuesta 22 de la spec; plan, sección 10, punto 6).
- Objetivo: quitar lo que sobra según la tabla "Eliminar" de la sección 8 del plan, sin tocar nada más.
- RF: 36. CA: 12 (no queda ningún texto de la limpieza), 21.
- Archivos: **eliminar entero** `test/data/repositories/driver_status/driver_status_repository_firebase_test.dart`;
  **recortar** `functions/registro_conductor.js` (`criterioLimpieza`), `functions/registro_conductor.test.js`
  (dos pruebas e import; origen `limpieza` → `quitar_conductor`), `functions/index.js`
  (`LOTE_LIMPIEZA`, `revisarActivaciones`), `functions/asignacion.emulador.js` (import, entrada y la
  prueba "004: limpieza…"), `lib/domain/models/driver_status.dart` (`CleanupReason`,
  `ActivationCleanupAccount`), `lib/data/services/driver_status/driver_status_firestore_service.dart`,
  `lib/data/repositories/driver_status/driver_status_repository{,_firebase}.dart`,
  `testing/fakes/fake_driver_status_repository.dart`,
  `test/data/services/driver_status/driver_status_firestore_service_test.dart` (grupo de la limpieza).
- Hecho cuando: `grep -ri "revisarActivaciones\|criterioLimpieza\|ActivationCleanup\|CleanupReason"` en
  `functions/`, `lib/`, `test/`, `testing/` y `rules-tests/` no encuentra nada; `npm test`,
  `npm run test:emulador`, `flutter analyze` y `flutter test` en verde; `node -e "require('./index.js')"`
  carga.

## T2 ✅ — Tarjeta y condición de trabajar (lógica pura)
- Objetivo: plan D-18, D-19, D-21, D-23, D-25 (selección de huérfanas), D-29, D-30, D-31, D-32;
  sección 6, "Lógica pura".
- RF: 16, 19, 20, 21, 25 (avisos), 33, 35, 38, 39, 40, 41. CA: 10 (funciones), 26, 28, 29, 33, 37, 38 (lógica).
- Archivos: crear `functions/tarjetas.js` y `functions/tarjetas.test.js`; modificar
  `functions/condicion_conductor.js` (+ `.test.js`), `functions/comisiones.js` (+ `.test.js`),
  `functions/registro_conductor.js` (+ `.test.js`), `functions/identidad.js` (+ `.test.js`).
- Pruebas primero: `tarjetaEnUso` (placa normalizada, tipo en uso, perfil viejo sin tipo, otro tipo
  aprobado); `CASOS` con la exigencia apagada, sin valor y encendida (con y sin marca; fase previa:
  recibe por rol, no acepta, motivo `tarjeta`); marca puesta y placa del perfil distinta → `tarjeta`;
  recargar no exige tarjeta; `envioTarjeta` (otra en revisión → `tarjeta_en_revision`; registro con los
  mismos campos que `_vehicleFields` + `rol`, `solicitudConductor`, `servicioActivo`; vehículo nuevo;
  suelta con la placa del perfil; la aprobada anterior del tipo se pierde y se borra); `decidirTarjeta`
  (motivo obligatorio, primera gana, aprobar guarda tipo, placa, quién y cuándo y pone la marca;
  rechazar no toca identidad, intentos, activación ni la otra tarjeta); `porDecisionDeRegistro`
  (`tarjetaVista` igual → aprueba; ausente u otro → suelta; rechazo → rechazada y fotos a borrar);
  D-29; `perdidasPorPerfil` (placa en `vehiculos`, placa de la raíz en uso, vehículo borrado; marca,
  modelo, color o foto no); `quitarActivacion` con solo tarjetas; `sueltaDesde`; `huerfanas` (sin
  `registrado` y > 1 h; con marca nunca); avisos de tarjeta sin rutas ni enlaces; `carpetasABorrar`
  con `tarjetas/` al eliminar la cuenta.
- Hecho cuando: `npm test` en `functions/` en verde.

## T3 ⚠ ✅ — Funciones (`index.js`, `asignacion.js`)
- Autorizado 2026-12-23 (plan, sección 10, puntos 3 a 5).
- Objetivo: cablear T2 (plan, sección 6, "`index.js` y `asignacion.js`"): `tarjetaEnviar`,
  `tarjetaDecidir`, `cambiarExigenciaTarjeta` (con el helper de presencias), `tarjetaVista` en
  `identidadDecidir` y `registroDecidir`, D-29, `quitarConductor` y `onCuentaEliminada` con tarjetas,
  disparador de `usuarios` (D-24, D-31, marca), filtro de `onConductorEstadoCambiado`, parte "tarjetas"
  de `tareasCada30Min`, tarjeta y placa en `aceptar`, `contraofertar` y `aceptarOferta`, mensajes nuevos.
- RF: 16, 18, 19, 20, 21, 26, 27, 33, 35, 38, 39, 40, 41. CA: 8 (con push por tarjeta), 23, 24, 28, 34,
  35, 37, 38.
- Archivos: `functions/index.js`, `functions/asignacion.js`, `functions/asignacion.test.js`,
  `functions/asignacion.emulador.js`.
- Pruebas primero (emulador): `tarjetaEnviar` sin fotos, con fotos de otro uid u otro `envioId`, con
  otra en revisión → no escribe nada ni en `usuarios` ni en `conductores_estado`; con fotos → perfil,
  registro y tarjeta juntos y los archivos con `registrado`; el disparador no pisa el registro de la
  función y anota "sin tarjeta" el de un perfil escrito directo (1.0.13); placa cambiada por otro
  camino → pierde la tarjeta, se borran sus fotos y cae la marca; `identidadDecidir` sin `tarjetaVista`
  deja la tarjeta suelta (respuesta 23); `quitarConductor` deja sin tarjetas ni carpeta; aceptar con la
  exigencia y sin marca, o con marca y placa distinta → `tarjeta`; encender la exigencia con la
  entrada en vigor borra la presencia de quien no la cumple; `onConfigComisionEscrita` no escribe nada
  al cambiar `exigirTarjeta`; las invocables nuevas rechazan a un no administrador (salvo
  `tarjetaEnviar`, que rechaza a un administrador y a quien no tiene sesión).
- Hecho cuando: `npm test` y `npm run test:emulador` en verde y `node -e "require('./index.js')"` carga.
- ✅ Ajustes del plan §16 hechos (2026-12-23): reenvío de "Ser conductor" con la tarjeta suelta o
  aprobada (`reutiliza`, `tarjeta_cambiada`, reemplazo de la suelta), aviso "Tu vehículo quedó aprobado
  en Ride." y aviso "Falta que un administrador revise tu tarjeta de propiedad." al aprobar un registro
  cuya tarjeta no quedó aprobada o con la exigencia encendida sin la marca.

## T4 ⚠ ✅ — Reglas de Firestore y de Storage
- Autorizado 2026-12-23 (plan, sección 10, puntos 1 y 2).
- Objetivo: plan D-22 y el bloque `tarjetas/` de `storage.rules` (sección 5).
- RF: 19, 26, 38, 39. CA: 10 (reglas), 13, 34 (Storage), 35 (reglas).
- Archivos: `firestore.rules`, `storage.rules`, `rules-tests/comision_identidad.test.js`,
  `rules-tests/storage.test.js` (y `rules-tests/helpers.js` si hace falta sembrar `exigirTarjeta`).
- Pruebas primero: `CASOS` con `config` (exigencia encendida, apagada y sin valor) en abiertas,
  asignación tras el fin de la membresía y presencia; fase previa con la exigencia: ve abiertas por rol;
  nadie escribe `tarjetas`, `tarjetaEnUso` ni `config/comision` desde la app (tampoco un administrador);
  peor caso de 9 lecturas con la exigencia encendida; Storage: leen dueño y administrador, no otro
  usuario; el dueño crea `frente.jpg` y `reverso.jpg` una vez; no otro nombre, no > 5 MB, no otro tipo,
  no con el metadato `registrado`; nadie reemplaza ni borra; las pruebas actuales siguen pasando.
- Hecho cuando: `npm test` en `rules-tests/` en verde.

## T5 ✅ — Tarjetas en data y dominio
- Objetivo: plan D-24, D-27, D-33 y sección 7 ("Domain" y "Data").
- RF: 17, 18, 19, 33, 38, 39, 40, 41. CA: 8, 27 (app), 36 (contador, lógica), 38 (lógica).
- Archivos: crear `lib/domain/models/vehicle_card.dart`,
  `lib/data/services/vehicle_card/vehicle_card_service.dart`,
  `test/data/services/vehicle_card/vehicle_card_service_test.dart`; modificar
  `lib/domain/models/{driver_status,identity_review}.dart`,
  `lib/data/services/{user/user_firestore_service,identity/identity_service,driver_status/driver_status_firestore_service}.dart`,
  `lib/data/repositories/{user/user_repository,user/user_repository_firebase,identity/identity_repository,identity/identity_repository_firebase,driver_status/driver_status_repository,driver_status/driver_status_repository_firebase}.dart`,
  `lib/config/dependencies.dart`, `testing/fakes/fake_{driver_status,identity,user}_repository.dart`,
  sus pruebas en `test/data/` y `test/domain/`.
- Pruebas primero: parse de `tarjetas`, `tarjetaEnUso`, `exigirTarjeta` y de documentos viejos sin
  ellos; `canReceive` con y sin `requiresCard`; `VehicleCardService` sube a `tarjetas/{uid}/{envioId}/`
  y solo después llama a `tarjetaEnviar`; si falla la subida no llama; sin red, error de conexión;
  `registerDriver` y `saveVehicle` con placa nueva van por la función y sin cambio de placa escriben
  como hoy; `watchPending` mezcla fotos, registros y tarjetas sueltas por fecha; `approve` manda
  `tarjetaVista`; `watchMissingCards` no cuenta deshabilitados ni con marca;
  `test/arquitectura_capas_test.dart` en verde.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## T6 ⚠ ✅ — Pantallas del cliente
- Autorizado 2026-12-23 (plan, sección 10, punto 7: `ios/Runner/Info.plist`, solo el texto del permiso
  de cámara).
- Objetivo: diálogo de RF-7 (sustituye la línea provisional de T5 vieja), nota del inicio de RF-37,
  "Validar identidad" con textos por rol y casilla, filas de Cuenta, cambiar foto (RF-22, RF-24),
  avisos tocados, texto del permiso de cámara.
- RF: 5, 7, 8, 9, 10, 11, 12, 13, 22, 23, 24, 25, 37. CA: 2, 3, 4, 7, 11, 12, 19, 32.
- Archivos: `lib/ui/confirm_trip/{view_models/confirm_trip_view_model,widgets/confirm_trip_submit_bar}.dart`,
  crear `lib/ui/confirm_trip/widgets/identity_required_dialog.dart`,
  `lib/ui/client_home/{view_models/client_home_view_model,widgets/client_home_screen}.dart`, crear
  `lib/ui/client_home/widgets/identity_note.dart`,
  `lib/ui/identity_validation/{view_models/identity_validation_view_model,widgets/identity_validation_screen}.dart`,
  `lib/ui/account/{view_models/account_view_model,view_models/edit_profile_view_model,widgets/account_screen,widgets/account_options,widgets/edit_profile_screen}.dart`,
  `lib/routing/notification_tap_handler.dart`, ⚠ `ios/Runner/Info.plist`; pruebas en `test/ui/`
  (`confirm_trip/identity_required_dialog_test.dart`, `client_home/identity_note_test.dart`).
- Pruebas primero: los cuatro diálogos con sus textos y destinos, lo elegido intacto; sin red, el
  aviso de hoy; la nota en sus cuatro variantes con la llave encendida y apagada, sin botón de cerrar,
  oculta si está validado y en modo conductor; "Autorizo y continuar" bloqueado sin la casilla, con los
  dos roles; fila "Validar identidad" con los cinco estados; bloqueo de foto con viaje en curso y no con
  búsqueda abierta.
- Hecho cuando: `flutter analyze` limpio, `flutter test` en verde y Reglas de pantallas revisadas
  (teléfono pequeño, grande y tablet, letra ampliada, claro y oscuro).

## T7 ✅ — Captura de la tarjeta y "Ser conductor"
- Objetivo: pantalla de la tarjeta (frente y reverso, solo cámara trasera, guía, vista previa y
  "Repetir"; modo "suelta" que envía y modo que devuelve las fotos), y "Ser conductor" que no se envía
  sin ellas (plan D-33; pregunta 1 del plan decide el marco).
- RF: 25 (textos de la tarjeta y del registro), 32, 33, 39. CA: 17, 34 (app), 19.
- Archivos: crear `lib/ui/vehicle_card/view_models/vehicle_card_view_model.dart`,
  `lib/ui/vehicle_card/widgets/vehicle_card_screen.dart`,
  `test/ui/vehicle_card/vehicle_card_view_model_test.dart`; modificar
  `lib/ui/driver_registration/{view_models/driver_registration_view_model,widgets/driver_registration_screen}.dart`,
  `lib/routing/app_routes.dart`, `lib/core/constants/rutas_app.dart`; pruebas en `test/ui/`.
- Pruebas primero: sin las dos fotos "Enviar" no envía; permiso de cámara negado o fallo de cámara o
  de red → no se envía nada y el formulario conserva lo escrito; sin galería; "Repetir" reemplaza la
  foto; un cliente validado no vuelve a "Validar identidad" al enviar.
- Hecho cuando: `flutter analyze` limpio, `flutter test` en verde y Reglas de pantallas revisadas.

## T8 ✅ — Pantallas del conductor
- Objetivo: avisos del registro (por enviar, en revisión, por corregir) y de la tarjeta (sin tarjeta,
  en revisión, por corregir; según exigencia y fase) en el inicio del conductor y en Cuenta; "Subir
  tarjeta" desde el aviso, Cuenta y "Mis vehículos"; diálogo de RF-40 en "Mis vehículos" (vehículo
  nuevo o placa cambiada; "Cancelar" no guarda); "Mi saldo" solo validado y aprobado; rechazo `tarjeta`
  al aceptar o contraofertar.
- RF: 19, 21, 25, 32, 33, 40, 41. CA: 27 (app), 30, 36, 37 (app).
- Archivos: `lib/ui/identity_validation/widgets/identity_status_banner.dart`,
  `lib/ui/driver_home/{view_models/driver_home_view_model,widgets/driver_home_dialogs}.dart`,
  `lib/ui/vehicles/{view_models/vehicles_view_model,widgets/vehicles_screen}.dart`,
  `lib/ui/account/{view_models/account_view_model,widgets/account_screen,widgets/account_options}.dart`;
  pruebas en `test/ui/`.
- Pruebas primero: cada variante del aviso con sus textos (`{recibir/aceptar}` por fase); con la
  exigencia apagada el aviso no impide trabajar; cambiar marca, modelo, color o foto guarda sin pedir
  tarjeta (foto o modelo, ya aprobado, avisa que vuelve a revisión; 2026-12-26); placa nueva o vehículo nuevo abren el diálogo y "Cancelar" no llama al repositorio; con la
  tarjeta en revisión "Mi saldo" sigue visible; rechazo `tarjeta` muestra "Sube la tarjeta…".
- Hecho cuando: `flutter analyze` limpio, `flutter test` en verde y Reglas de pantallas revisadas.
- Hecho: texto de pérdida de la tarjeta aprobada al cambiar la placa (respuesta 26).

## T9 ✅ — Pantallas del administrador
- Objetivo: "N clientes por validar" y "N tarjetas por revisar"; lista con filtro y etiquetas
  ("Cliente", "Conductor", "Registro de conductor", "Tarjeta de propiedad"); revisión de fotos con
  textos por rol, rol cambiado, sin registro, y el registro con su tarjeta (manda `tarjetaVista`);
  revisión de registro sin fotos y de tarjeta suelta (frente y reverso ampliables, placa, vehículo,
  foto del vehículo y del conductor; rechazo con motivo obligatorio); Configuración con la llave y la
  exigencia de tarjeta (confirmaciones, "N conductores sin tarjeta aprobada", error sin red); error de
  "Quitar conductor".
- RF: 2, 14 a 18, 25, 33, 35, 38, 39, 40, 41. CA: 8, 9, 12, 15, 24, 26, 35 (app), 36 (contador), 38, 19.
- Archivos: `lib/ui/admin_home/{view_models/admin_home_view_model,widgets/pending_list}.dart`,
  `lib/ui/admin_identity/{view_models/admin_identity_view_model,widgets/admin_identity_list_view,widgets/admin_identity_review_screen}.dart`,
  crear `lib/ui/admin_identity/widgets/admin_vehicle_review_screen.dart`,
  `lib/ui/admin_settings/{view_models/admin_settings_view_model,widgets/admin_settings_screen}.dart`,
  `lib/ui/admin_driver/widgets/admin_driver_screen.dart`; pruebas en `test/ui/`
  (`admin_identity/admin_vehicle_review_test.dart`).
- Pruebas primero: contadores con 0, 1 y N (y ocultos en 0); filtro; etiqueta que cambia con
  `rolCuenta`; mensajes de RF-25 tras aprobar (cliente, rol cambiado, sin registro, "Sin tarjeta de
  propiedad: la enviará después."); aprobar el registro con tarjeta manda su `envioId`; rechazar sin
  motivo no envía; llave y exigencia con confirmación y error sin red; contador de conductores sin
  tarjeta.
- Hecho cuando: `flutter analyze` limpio, `flutter test` en verde y Reglas de pantallas revisadas.

## T10 ✅ — Cierre y verificación manual (documentación y suites; dispositivo por hacer)
- Objetivo: árbol de `AGENTS.md` (archivos nuevos), `MEMORY.md` (estado y orden de publicación de la
  004), lista de pruebas en dispositivo del plan (sección 13) con sus resultados.
- RF: 29, 34 (fuera del código: Remote Config, cuentas y notas de revisión). CA: 16, 18, 19, 20, 21,
  22, 23.
- Archivos: `AGENTS.md`, `MEMORY.md`, este archivo (marcar hechas).
- Hecho cuando: `flutter analyze`, `flutter test`, `npm test` y `npm run test:emulador` en `functions/`
  y `npm test` en `rules-tests/` en verde, y las pruebas en dispositivo con las dos exigencias apagadas
  y CA-23 hechas. La exigencia de tarjeta encendida se prueba en vivo solo tras el paso 5 y la llave
  solo tras el paso 6 (CA-2, CA-3, CA-5, CA-15 y CA-35 en vivo, CA-20): quedan anotadas como
  pendientes, no bloquean cerrar T10. Nunca encender ninguna antes en producción.

- Suites al cerrar T10 (2026-12-23): `flutter analyze` con las 3 infos de siempre, flutter 1571,
  functions 301, emulador 53, rules-tests 427, todas en verde.

### Pruebas en dispositivo (plan, sección 13)
Android e iPhone reales, cuentas de prueba. CA-19 en cada una: claro, oscuro, letra grande, teléfono
pequeño, grande y tablet. Estado: ☐ por hacer.
**Con las dos exigencias apagadas (seguro en producción; bloquean el cierre de la spec):**
- ☐ CA-4 (sin validar: inicio, búsqueda, favoritos, historial y cuenta sin diálogos, con la nota).
- ☐ CA-6 (aprobar a un cliente) y CA-7 (sin autorización no hay captura).
- ☐ CA-8 (fotos, registros y tarjetas en la lista del administrador, con filtro y etiquetas).
- ☐ CA-9 (rol cambiado entre enviar y decidir) y CA-11 (aviso antes de cambiar la foto validada).
- ☐ CA-17 (conductor validado pide como cliente sin más pasos).
- ☐ CA-24 y "Quitar conductor" (la cuenta queda cliente, sin aprobación ni tarjetas; error sin red).
- ☐ CA-30 (avisos del registro en modo conductor) y CA-32 (nota del inicio, variantes de llave apagada).
- ☐ CA-34 (captura de la tarjeta: solo cámara, "Repetir", sin permiso, sin red; "Ser conductor" no
  se envía sin las dos fotos y conserva lo escrito).
- ☐ CA-36 (aviso y envío de la tarjeta con la exigencia apagada) y CA-37 ("Mis vehículos": placa
  nueva o vehículo nuevo abren el diálogo, "Cancelar" no guarda, aviso de pérdida de la aprobada).
- ☐ CA-23: teléfono en la 1.0.13 contra reglas y funciones de la 004 (recibe y acepta como hoy) y
  un panel 1.0.13 que aprueba fotos con tarjeta (la tarjeta queda suelta).
**Pendientes por diseño (no bloquean cerrar T10; nunca encender antes en producción):**
- ☐ Tras el paso 5 (exigencia de tarjeta encendida): CA-35 en vivo, CA-36 y CA-37 encendida.
- ☐ Tras el paso 6 (llave de clientes encendida): CA-2, CA-3, CA-5, CA-15 en vivo y CA-20.
- ☐ CA-16 y CA-18 durante el orden de publicación; CA-22 fuera del código (legal y tiendas).

## Cambio del 2026-12-24 (respuesta 31): sin casilla, nota tras el globo, conductor validado
Plan: D-34 a D-37 y sección 17. Ningún archivo se crea, mueve ni elimina entero; nada de "Pregunta
antes" (sin reglas, dependencias, campos de `usuarios` ni archivos fuera de la feature). Mismas
condiciones que arriba: pruebas primero, sin commit ni despliegue.

## T11 ✅ — Servidor sin casilla de mayoría de edad
- Objetivo: `enviar` no mira la casilla con ningún rol; `autorizar` guarda solo versión y hora (D-34).
- RF: 12. CA: 31 (funciones), 23 (la 1.0.13 sigue igual).
- Archivos (modificar): `functions/identidad.test.js`, `functions/identidad.js`, `functions/index.js`.
- Pruebas primero, en `identidad.test.js`:
  - sustituir "sin la casilla de mayoría de edad → sin_mayoria…" y las de `revisarMayoria` (hoy
    ~320-347) por: `enviar` deja "en_revision" con rol `cliente` y `conductor` y autorización
    `{version: '2026-12-21'}`, `{version: '2026-12-23', mayorDeEdad: false}`, `{…, mayorDeEdad: true}`
    y `{version: '2026-12-24'}` (8 casos);
  - `autorizar('2026-12-24', AHORA)` → `{autorizacion: {version: '2026-12-24', en: AHORA}}`, sin
    `mayorDeEdad`; versión vacía sigue dando `argumento`;
  - sin autorización sigue `sin_autorizacion` y bloqueada sigue `bloqueada`.
- Código: borrar `VERSION_SIN_CASILLA`, `revisarMayoria`, su export y su llamada; `autorizar(version,
  ahora)`; en `index.js`, `identidadAutorizar` con `autorizar(request.data?.version,
  FieldValue.serverTimestamp())`, fuera `sin_mayoria` de `MENSAJES_IDENTIDAD` y el comentario al día.
- Hecho cuando: `cd functions && npm test` en verde, `node -e "require('./index.js')"` carga,
  `grep -rn "revisarMayoria\|sin_mayoria\|VERSION_SIN_CASILLA" functions/` vacío, y
  `npm run test:emulador` en verde si hay Java 21 + firebase-tools (si no, anotarlo como pendiente).

## T12 ✅ — App sin casilla de mayoría de edad
- Objetivo: la autorización no lleva casilla con ningún rol; una autorización vigente de cualquier
  versión vale en los dos modos (D-35).
- RF: 12, 25 (botones "No autorizo · Autorizo y continuar"). CA: 7, 31 (app).
- Archivos (modificar):
  - pruebas: `test/data/services/identity/identity_service_test.dart`,
    `test/data/services/driver_status/driver_status_firestore_service_test.dart`,
    `test/ui/identity_validation/view_models/identity_validation_view_model_test.dart`,
    `test/ui/identity_validation/widgets/identity_validation_screen_test.dart`;
  - código: `testing/fakes/fake_identity_repository.dart`,
    `lib/data/services/identity/identity_service.dart`,
    `lib/data/repositories/identity/identity_repository.dart`,
    `lib/data/repositories/identity/identity_repository_firebase.dart`,
    `lib/domain/models/driver_status.dart`,
    `lib/data/services/driver_status/driver_status_firestore_service.dart`,
    `lib/ui/identity_validation/view_models/identity_validation_view_model.dart`,
    `lib/ui/identity_validation/widgets/identity_validation_screen.dart`.
- Pruebas primero:
  - servicio: `consent('v1')` llama a `identidadAutorizar` con `{'version': 'v1'}` exactamente;
  - VM: `consent` llama `consent:2026-12-24` sin tocar nada antes; con `DriverStatus(consented: true)`
    (sin la casilla) y rol de cliente, `step` no es `consent` (va a la foto o a las capturas), igual
    con rol de conductor: el caso del usuario (autoriza en modo conductor, pasa a cliente);
  - pantalla: sin "Soy mayor de edad" con rol de cliente ni de conductor; "Autorizo y continuar"
    activo al entrar y su toque llama `consent:2026-12-24`;
  - quitar `consentedAsAdult` de las pruebas que lo usan (`driver_status_firestore_service_test`,
    VM y pantalla) y la marca `:adulto` del fake.
- Código: como D-35; `identityConsentVersion = '2026-12-24'` con su comentario al día; borrar
  `_AdultCheck` y los imports que queden sin uso.
- Hecho cuando: `flutter analyze` limpio (las 3 infos de siempre), `flutter test` en verde,
  `grep -rn "consentedAsAdult\|setAdult\|Soy mayor de edad\|adult:" lib test testing` vacío, y Reglas
  de pantallas revisadas en el paso de autorización (pequeño, grande, tablet, letra ampliada, claro y
  oscuro: sin hueco donde estaba la casilla).

## T13 ✅ — La nota "Valida tu identidad" sale después del globo de la recogida
- Objetivo: la nota nunca a la vez que el globo; sale al cerrarse el globo o al terminar la entrada
  si no hay globo; se oculta si el globo aparece después (D-36). Llave encendida o apagada, igual.
- RF: 37. CA: 32.
- Archivos (modificar): `test/ui/client_home/widgets/client_home_screen_test.dart`,
  `lib/ui/client_home/widgets/client_home_screen.dart`.
- Pruebas primero (con `FakeSessionRepository`, como las del globo que ya existen):
  - `pickupHintDue = true`: tras la entrada se ve el globo y **no** la nota; al tocar "Cerrar" sale la
    nota;
  - `pickupHintDue = true`: tras 9 s el globo se va solo y sale la nota;
  - `pickupHintDue = false` (ya salió hoy): la nota sale al terminar la entrada (la prueba de hoy
    "sin validar: nota bajo la búsqueda" sigue en verde);
  - sin `welcomed`: con la bienvenida abierta no hay nota; tras "No, gracias" sí;
  - si el fake de ubicación permite que la dirección llegue tarde: la nota visible se oculta cuando
    aparece el globo y vuelve al cerrarlo (si no lo permite, anotarlo y cubrirlo en el teléfono);
  - validada: ni nota ni cambio en el globo.
- Código: `_checkingPickupHint` en `_maybeShowPickupHint` (true tras pasar las condiciones, false en
  cuanto `takePickupHint` responde, con `setState`) y la nota dentro de
  `if (_welcomeDone && _pickupHint == null && !_checkingPickupHint)`. Sin tocar el VM ni la sesión.
- Hecho cuando: `flutter analyze` limpio, `flutter test` en verde y Reglas de pantallas revisadas en el
  inicio (la nota aparece sin mover la búsqueda de sitio de forma brusca ni causar overflow, en
  pequeño, grande, tablet, letra ampliada, claro y oscuro).
- Hecho: la dirección tardía se cubre con un `FakeLocationRepository` de la prueba que responde
  cuando ella quiere; en el teléfono falta ver el globo y la nota en claro, oscuro y tablet.

## T14 ✅ — Pruebas: cuenta validada sin aviso de identidad en el inicio del conductor
- Objetivo: fijar que la validación del modo cliente vale en el modo conductor (D-37). Sin código de
  la app; si una prueba falla, parar y avisar antes de tocar `driver_home/`.
- RF: 31. CA: 17.
- Archivos (modificar): `test/ui/driver_home/view_models/driver_home_view_model_test.dart`,
  `test/ui/driver_home/widgets/driver_home_screen_test.dart`.
- Pruebas:
  - VM: antes de que llegue el estado, `identityAlert` es `null`; con `DriverStatus(identity:
    verified, accountRole: AccountRole.client)` sin activación ni registro, `identityAlert` es `null`
    y `registrationAlert` es "por enviar";
  - pantalla: ese mismo estado muestra "Envía tu registro de conductor" y no "Valida tu identidad"
    ni "Validar identidad", ni al primer cuadro (antes de que cargue) ni después.
- Hecho cuando: `flutter analyze` limpio y `flutter test` en verde.

## T15 ✅ — Cierre del cambio y pruebas en el teléfono
- Objetivo: marcar T11-T14, anotar en `MEMORY.md` que la casilla se quitó (y que las funciones de la
  004 se despliegan con D-34, plan sección 17) y hacer las pruebas en dispositivo.
- RF: 12, 31, 34 (notas de revisión: el camino ya no tiene casilla), 37. CA: 7, 17, 18, 19, 31, 32.
- Archivos (modificar): este archivo, `MEMORY.md`.
- Hecho cuando: `flutter analyze`, `flutter test` y `cd functions && npm test` en verde, y las pruebas
  de abajo hechas o anotadas como pendientes.

### Pruebas en el teléfono del cambio (Android e iPhone, cuentas de prueba, llave apagada)
Pendientes todas. Antes de probar como cliente, las funciones de T11 tienen que estar desplegadas
(el despliegue lo hace el usuario, no un agente; sin ellas el servidor sigue pidiendo la casilla).
Si sale otra vez "solo se puede validar conductor", revisar `rolCuenta` con `usuarios/{uid}.rol` de esa cuenta (plan D-34).
- ☐ CA-31: modo conductor → "Validar identidad" sin casilla → "Autorizo y continuar" → salir sin fotos
  → modo cliente → "Validar identidad" no pide autorizar otra vez → 3 fotos → "En revisión", sin
  error. Repetir empezando en modo cliente. Si sale "Solo una cuenta de cliente o de conductor…",
  parar y revisar el rol de esa cuenta (plan D-34).
- ☐ CA-31: cuenta que autorizó con la casilla (compilación del 2026-12-23) envía sin autorizar otra
  vez, en los dos modos.
- ☐ CA-32: cuenta nueva → bienvenida (y recorrido) → globo sin nota → al cerrarse (8 s, X o tocar la
  dirección) sale la nota; mismo día, al volver, la nota sale sin globo; con GPS apagado o recogida
  elegida a mano, sale al terminar la entrada; claro, oscuro, letra grande, pequeño y tablet.
- ☐ CA-17: cuenta validada como cliente → modo conductor: sin aviso ni diálogo de validar identidad
  (tampoco al cargar), solo "Envía tu registro de conductor"; en Cuenta, "Validada".
- ☐ Reglas de pantallas del paso de autorización sin la casilla: teléfono pequeño, grande y tablet,
  claro y oscuro, letra grande; "Autorizo y continuar" visible y activo sin nada que marcar.
