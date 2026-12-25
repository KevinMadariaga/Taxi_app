# Plan 004 — Validación de identidad del cliente y tarjeta de propiedad
Estado: borrador 2026-12-23 (reescrito para la spec aprobada el 2026-12-23). El plan anterior, aprobado
el 2026-12-22, queda sustituido; sus decisiones D-1 a D-17 siguen valiendo salvo las marcadas abajo,
porque el código ya escrito las cita. Cambio del 2026-12-24 (respuesta 31): D-34 a D-37 y sección 17,
borrador por aprobar.
Spec: `specs/004-validacion-identidad-cliente/spec.md` (aprobada 2026-12-23). Tareas: `tasks.md`.
Sale en la versión siguiente a la 1.0.13. Parte del código ya escrito en `dev` (T1 a T6 del plan
anterior, sin commit ni publicar) y no lo rehace.

## 1. Resumen
- **Identidad, una por cuenta** en `conductores_estado/{uid}` (002). La llave de clientes sigue en
  `config/clientes` y la creación de la solicitud en una transacción: ya hecho, no cambia.
- **Trabajar = identidad validada + `activadoEn`** (ya hecho) **+ la marca `tarjetaEnUso`** cuando
  `config/comision.exigirTarjeta` está encendida. Reglas y funciones leen esa marca del documento que
  ya leen: **ninguna lectura nueva** en las reglas.
- **Tarjetas por vehículo** en `conductores_estado/{uid}.tarjetas.{carro|moto}`, escritas solo por el
  servidor. Las fotos van a Storage `tarjetas/{uid}/{envioId}/{frente,reverso}.jpg`.
- **Una función de envío, `tarjetaEnviar`**, para las tres entradas: "Ser conductor" (escribe el
  perfil y el registro con su tarjeta en una transacción), vehículo nuevo o placa cambiada en "Mis
  vehículos", y tarjeta suelta de un conductor actual. La 1.0.13 sigue escribiendo el perfil
  directamente y el disparador lo anota como registro "sin tarjeta".
- **Decisiones:** `tarjetaDecidir` (tarjeta suelta) y `tarjetaVista` en `identidadDecidir` y
  `registroDecidir` (tarjeta del registro). Sin `tarjetaVista` (panel de la 1.0.13) nunca se aprueba
  una tarjeta.
- **Sobra la limpieza** (`revisarActivaciones`, `criterioLimpieza` y su parte en data): se borra en la
  primera tarea.
- Sin colecciones nuevas, sin canales nuevos, sin dependencias nuevas (pregunta 1), sin tareas
  programadas nuevas (el barrido de fotos va en `tareasCada30Min`), sin índices compuestos nuevos.

## 2. Lo ya hecho (T1 a T6 del plan anterior): qué queda, qué cambia y qué sobra
| Pieza (tarea vieja) | Queda igual | Cambia | Sobra |
|---|---|---|---|
| `condicion_conductor.js` (T1) | `activadoEn` en `puedeRecibir`; motivo `identidad` sin activar | `puedeRecibir(estado, ahora, config)` y `puedeAceptar(..., {config, perfil})` con la tarjeta, motivo `tarjeta`; `CASOS` con `config` | — |
| `wompi.js` (T1) | `puedeRecargar` con `activadoEn`, sin tarjeta (RF-19, respuesta 21) | — | — |
| `comisiones.js` | — | `debeSalir`, `pierdeRecibir`, `presenciasAQuitar` pasan `config` a `puedeRecibir` | — |
| `identidad.js` (T2) | rol validable, `autorizar` con mayoría, `enviar` con rol, avisos por rol, decisión con rol al decidir y activación | `decidir`: rechazo "por los datos" con registro enviado también rechaza el registro (D-29); `carpetasABorrar` con `tarjetas/` al eliminar la cuenta | — |
| `registro_conductor.js` (T2) | `rolCuenta`, `tienePlaca`, `registroEnviado`, `esEnvioDeRegistro`, `esQuitarDePanelAnterior`, `decidirRegistro` (primera gana, motivo) | `cambiosPorEnvio` con `origen: 'perfil'`; `quitarActivacion` quita también las tarjetas; `decidirRegistro` devuelve qué hacer con la tarjeta | `criterioLimpieza` |
| `membresias.js` (T2) | aviso con `esEnvioDeRegistro` | — | — |
| `index.js` (T3) | `cambiarExigenciaClientes`, `identidadAutorizar`, `identidadEnviar`, `identidadRetirarAutorizacion`, `rolCuenta` y panel anterior en el disparador | disparador (registro de la app, pérdida de tarjeta, marca), `quitarConductor` y `onCuentaEliminada` (tarjetas y fotos), `registroDecidir` e `identidadDecidir` (`tarjetaVista`), `onConductorEstadoCambiado` (filtro con la marca), `activarEntradaEnVigor` (helper de presencias) | `revisarActivaciones`, `LOTE_LIMPIEZA` |
| `asignacion.js` | — | tarjeta y placa del perfil al aceptar, contraofertar y aceptar contraoferta | — |
| `asignacion.emulador.js` (T3) | pruebas de llave, quitar, panel anterior, registro | lista de "no administrador" con las invocables nuevas | prueba de la limpieza |
| `firestore.rules` + índice (T4) | `puedePedir`, `rutaPermitida`, `activadoEn`, índice de `registro.pendiente` | `estadoPuedeRecibir(estado, c)` con la marca; `puedeRecibir(uid, c)` en sus 4 usos; presencia con `c` | — |
| `rules-tests` (T4) | `identidad_clientes.test.js` | `comision_identidad.test.js` (casos con exigencia), `storage.test.js` (tarjetas) | — |
| Crear solicitud en transacción (T5) | todo (`TripNeedsIdentity`, relectura, `findActive(onTripOnly)`) | la línea provisional de `confirm_trip_submit_bar.dart` la sustituye el diálogo (T6 nueva) | — |
| `driver_status.dart` (T6) | activación, registro, `accountRole`, `consentedAsAdult` | tarjetas, `cardInUse`, `canReceive(now, requiresCard:)`, `CommissionProgram.requiresCard` | `CleanupReason`, `ActivationCleanupAccount` |
| `identity_review.dart` (T6) | registro sin fotos, `ReviewFilter`, `IdentityApproval` | tercer tipo: tarjeta suelta; la tarjeta del registro | — |
| `identity_service` / `identity_repository` (T6) | llave, consentimiento, cola unida, `registroDecidir` | tercera consulta (tarjetas), `tarjetaVista`, decisiones de tarjeta, enlaces de sus fotos | — |
| `driver_status_firestore_service` / repositorio (T6) | `watch`, `watchProgram`, activar, terminar | `requiresCard`, `watchMissingCards`, `setCardRequirement` | `previewActivationCleanup`, `runActivationCleanup`, `_cleanup` |
| `managed_user` `removeDriver` (T6) | llama a `quitarConductor` | — | — |
| `support_alerts_service` (T6) | sin aviso local de clientes; las tarjetas no avisan | — | — |
| Fakes (T6) | identidad, managed_user, trip_request | `fake_{driver_status,identity,user}_repository` con tarjetas | la limpieza de `fake_driver_status_repository` |
| `admin_identity/` (T6, mínimos) | compila con `submission` opcional | lo rehace T9 nueva | — |

## 3. Decisiones técnicas
**Siguen del plan anterior:** D-1, D-2, D-3 (la llave de clientes en `config/clientes`), D-4, D-5,
D-6 (con D-23), D-7, D-8 (`rolCuenta`, autorizado), D-9, D-10 (con D-32), D-11 (con D-32), D-13,
D-14, D-15 (con estados de tarjeta, D-26), D-16, D-17. **D-12 (limpieza): sustituida** por la
exigencia de tarjeta (spec RF-36).

| # | Decisión | Por qué | Descartado |
|---|---|---|---|
| D-18 | **Marca "tarjeta del vehículo en uso"** = `conductores_estado/{uid}.tarjetaEnUso` (bool). La calcula una sola función pura, `tarjetas.tarjetaEnUso(perfil, tarjetas)`: hay una `tarjetas.{tipo}` con `estado: 'aprobada'` cuya `placa` es la placa de la raíz de `usuarios` normalizada (mayúsculas, sin espacios) y, si el perfil tiene `tipoVehiculo`, del mismo tipo. La recalcula y escribe (solo si cambia) cada escritura del servidor que toca vehículo o tarjetas: el disparador de `usuarios` (si cambian `placa`, `tipoVehiculo` o `vehiculos`), `tarjetaEnviar`, `tarjetaDecidir`, `identidadDecidir`, `registroDecidir`, `quitarConductor`. | Las reglas leen `conductores_estado` (ya lo leen) y no pueden leer `usuarios` del conductor sin otra lectura; la placa de la raíz la escribe el dueño. Un booleano no suma lecturas ni lógica en las reglas. | Guardar las placas aprobadas y compararlas en las reglas con `usuarios` (+1 lectura en cada rama y depender de un campo que el dueño escribe). |
| D-19 | **Cómo dice una decisión que se vio la tarjeta:** `identidadDecidir` y `registroDecidir` reciben `tarjetaVista` = el `envioId` de la tarjeta que mostró la revisión. Solo si coincide con `tarjetas.{tipo}.envioId` en revisión se aprueba la tarjeta con el registro. Sin el campo (panel de la 1.0.13) o con otro `envioId`, la tarjeta sigue en revisión y pasa a **suelta** (`conRegistro: false`), así sale en la lista como "Tarjeta de propiedad" (respuesta 23). Lo mismo con rol de cliente (RF-16). Una suelta vuelve a `conRegistro: true` solo si se reenvía "Ser conductor" con ella (D-23, respuesta 25). | RF-16: "una decisión sin esa indicación nunca aprueba una tarjeta". El `envioId` impide aprobar una tarjeta reenviada entre abrir la revisión y decidir (mismo criterio que el `envioId` de las fotos, 002 RF-24). | Un booleano `vioTarjeta` (aprobaría una tarjeta distinta de la que vio). |
| D-20 | **Exigencia de tarjeta** = `config/comision.exigirTarjeta` (bool) + `exigirTarjetaPor`, `exigirTarjetaEn`. Sin el campo, apagada. La escribe solo `cambiarExigenciaTarjeta({encender})` (administrador, `set` con `merge`). Al encenderla con la entrada en vigor ya puesta, quita en el acto la presencia de quien ya no puede recibir (el mismo helper que `activarEntradaEnVigor`, extraído). **`onConfigComisionEscrita` lo ignora:** solo compara `pruebas` (`cambiosPruebas`), así que el campo nuevo da 0 cambios y sale sin escribir; una prueba lo fija. | Spec ("Datos afectados"): las reglas y funciones que la necesitan ya leen `config/comision`. | Un documento propio (`config/tarjetas`: +2 lecturas en las reglas). |
| D-21 | **Funciones:** `puedeRecibir(estado, ahora, config = null)` exige `tarjetaEnUso === true` si `config.exigirTarjeta === true`. `puedeAceptar(estado, valor, ahora, {..., config, perfil})` revisa en este orden: identidad y activación (`identidad`), **tarjeta** (`tarjeta`: con la exigencia, `tarjetaEnUso` **y** `tarjetaEnUso(perfil, estado.tarjetas)` con el perfil leído en la transacción), y después lo de hoy. `asignacion.js` ya lee `usuarios/{uid}` y `config/comision` en el `getAll` de las tres transacciones: la comparación de la placa no suma lecturas. Motivo nuevo `tarjeta`, mensaje "Sube la tarjeta de propiedad de tu vehículo para aceptar solicitudes". `aceptarContraoferta` lo convierte en `no_disponible`, como hoy. | RF-19: misma marca en reglas y funciones y, al aceptar, la placa del momento. Con un motivo propio la app nueva muestra el aviso de la tarjeta. | Reusar `identidad` (la app nueva diría "valida tu identidad" a quien ya está validado). La 1.0.13 ve un error genérico: ese día ya tiene la actualización obligatoria (RF-29, aceptado). |
| D-22 | **Reglas:** `estadoPuedeRecibir(estado, c)` añade `(c.get('exigirTarjeta', false) != true \|\| estado.get('tarjetaEnUso', false) == true)`; `puedeRecibir(uid, c)` recibe la configuración que ya se leyó en sus cuatro usos (`conductorAjenoPuedeEscribir`, `asignacionTrasMembresia` y `trasFinDeMembresia` vía `actualizaAbierta(c)`, `abiertaLegible`) y la presencia pasa a `presenciaPermitida(c)` con un solo `comision()`. La rama de la fase previa (`isConductorRole`) y la de la membresía no cambian (RF-19). | Sin lecturas nuevas (tabla de la sección 5). | Leer `config/comision` dentro de `estadoPuedeRecibir` (+2 lecturas por uso). |
| D-23 | **Una función de envío: `tarjetaEnviar({envioId, tipo, registro, vehiculo?, enUso?})`.** Comprueba sesión y rol validable (cliente o conductor; admin no), `envioId` válido, que `frente.jpg` y `reverso.jpg` existen en `tarjetas/{uid}/{envioId}/`, y que no hay otra tarjeta en revisión para ese `tipo`. **Reenvío con tarjeta suelta (respuesta 25):** con `registro: true` y `envioId` igual a `tarjetas.{tipo}.envioId`, no busca fotos nuevas: acepta si esa tarjeta está en revisión con `conRegistro: false` o aprobada, y su `placa` es la del `vehiculo` enviado normalizada; la deja como está y, si estaba en revisión, pone `conRegistro: true` (conserva su `enviadoEn`); si está rechazada o la placa no coincide, `tarjeta_cambiada` sin escribir nada. Con `registro: true` y otro `envioId`, una suelta en revisión de ese `tipo` no bloquea: se reemplaza por la nueva y su carpeta va a `borrar`. Fuera del registro (RF-40, RF-41) sigue el rechazo `tarjeta_en_revision`. Marca los dos archivos como registrados (D-24) y, en **una transacción**, escribe: con `registro: true`, en `usuarios` los mismos campos y valores que hoy escribe `UserFirestoreService.registerDriver` (`vehiculos.{tipo}`, raíz del vehículo, `rol`, `solicitudConductor`, `solicitudConductorAt`, `servicioActivo: false`, `updatedAt`) y en `conductores_estado` el `registro` (`enviadoEn` = la misma hora del servidor, `conIdentidad`, `pendiente`, `origen: 'app'`, `tarjeta: tipo`); con `vehiculo` y sin registro, los campos de hoy de `saveVehicle` (vehículo nuevo o placa cambiada, RF-40); sin `vehiculo`, la tarjeta del vehículo que ya tiene (RF-41, placa del perfil). En todos, `tarjetas.{tipo}` en revisión, pérdida de la tarjeta aprobada anterior de ese tipo (D-25) y la marca (D-18). | RF-33 y RF-40: todo o nada; un solo lugar que valida fotos y escribe. Reutilizar por `envioId` no añade parámetros: la app ya conoce el de la suelta (`VehicleCard.submissionId`) y el servidor comprueba estado y placa. | Dos funciones (registro y tarjeta), que repetirían la validación de fotos y la transacción. Un booleano `reutilizar` (no diría cuál tarjeta vio la app, mismo criterio que D-19). |
| D-24 | **Convivencia con `registerDriver` y la 1.0.13:** la versión nueva deja de escribir "Ser conductor" y el vehículo nuevo o la placa nueva en el perfil: `UserRepository.registerDriver` y `saveVehicle` (con placa cambiada o vehículo nuevo) suben las fotos y llaman a `tarjetaEnviar`; `saveVehicle` sin cambio de placa (marca, modelo, color, foto, poner en uso) sigue escribiendo directo como hoy. La 1.0.13 escribe el perfil directo: el disparador ve `esEnvioDeRegistro` y, **salvo que `registro.origen == 'app'` y `registro.enviadoEn == solicitudConductorAt`** (la función escribió los dos con la hora del mismo commit), anota el registro con `origen: 'perfil'` y sin tarjeta ("Sin tarjeta de propiedad"). Una prueba de emulador fija que el registro de la función no se pisa. | Spec RF-33, "Cómo llega un registro". Las reglas de `usuarios` no cambian: la 1.0.13 sigue funcionando (CA-23) y una app modificada que escriba el perfil queda como la 1.0.13, sin tarjeta. | Prohibir en las reglas que el dueño escriba `solicitudConductor` (rompe la 1.0.13). |
| D-25 | **Fotos de tarjetas en Storage:** `tarjetas/{uid}/{envioId}/{frente,reverso}.jpg`; leen el dueño y los administradores; el dueño crea cada archivo una vez, imagen de menos de 5 MB y **sin el metadato `registrado`**; nadie actualiza ni borra desde la app. `tarjetaEnviar` pone `registrado` en los dos archivos **antes** de la transacción y lo quita si la transacción falla. **Barrido (RF-39, "fotos sin envío"):** una parte nueva de `tareasCada30Min` lista `tarjetas/` y borra los archivos sin `registrado` creados hace más de 1 h: como mucho ~1 h 30 después de subirlos (≤ 24 h). `ponytail:` lista la carpeta entera cada 30 min; si pasa de ~50.000 archivos, guardar la última pasada y listar solo lo nuevo. | Sin lecturas de Firestore por archivo y sin tarea nueva: Cloud Scheduler da 3 gratis y ya se usan las 3 (comentario de `tareasCada30Min`). La regla de Storage impide que el dueño se ponga la marca. | Tarea programada propia (sería la 4.ª, de pago). Leer `conductores_estado` por cada archivo (miles de lecturas cada 30 min). |
| D-26 | **Borrado de las fotos en cada caso** (después del commit; un fallo queda en el registro de la función, como `borrarCarpetas`; la tarjeta ya no las referencia): ver la tabla de la sección 4. De una tarjeta borrada quedan solo sus decisiones en `decisiones/` (quién y cuándo). | Spec RF-39 y respuesta 24. | Guardar las fotos de tarjetas que pierden la aprobación. |
| D-27 | **Lista y contadores del administrador:** la raíz lleva `tarjetaSueltaDesde` (la tarjeta en revisión más antigua con `conRegistro: false`; sin ninguna, el campo se borra), que escribe el servidor con cada cambio de tarjetas (también cuando D-23 reutiliza o reemplaza una suelta: sale de la lista en la misma transacción). `watchPending` suma una tercera consulta `orderBy('tarjetaSueltaDesde')` (índice automático de un campo: sin índice compuesto). "N tarjetas por revisar" = esos elementos; "N clientes por validar", como hoy (D-14). "N conductores sin tarjeta aprobada" (Configuración): consulta `activadoEn != null` y la app cuenta los que no tienen `deshabilitado` ni `tarjetaEnUso`. `ponytail:` todos los aprobados en memoria; si pasan de ~2.000, un contador que mantenga el servidor. La tarjeta de un registro se muestra dentro de la revisión de ese registro o de esas fotos (`conRegistro: true`). | Una consulta por cosa, sin campos de conteo que mantener. | Consultar `tarjetas.carro.estado` y `tarjetas.moto.estado` (dos consultas más e índices). |
| D-28 | **Historial:** las decisiones de tarjeta van en `conductores_estado/{uid}/decisiones` con `tipo: 'tarjeta'`, `vehiculo`, `placa`, `decision` (`aprobar`/`rechazar`), `motivo`, `por`, `en`. La pérdida de la aprobación no añade decisión (la aprobación ya quedó con quién y cuándo). | Reglas de lectura sin cambios (spec, permiso 3). | Subcolección nueva (necesita reglas nuevas). Consecuencia aceptada: el historial de la 1.0.13 muestra una tarjeta rechazada como "rechazada por los datos". |
| D-29 | **Rechazo "por los datos" en la revisión de fotos** con registro enviado y sin activación (rol conductor): además de lo de hoy, `registro.rechazo` con el motivo, `usuarios.solicitudConductor = false` en la misma transacción y la tarjeta del registro rechazada con sus fotos borradas (RF-16). Hoy `identidad.decidir` no lo hace: cambia. | Spec, caso límite "Rechazan el registro por los datos en la revisión con las fotos". | — |
| D-30 | **Avisos nuevos:** `identidad_tarjeta_aprobada` ("Tarjeta de propiedad aprobada · Tu vehículo quedó aprobado en Ride.", spec RF-25) e `identidad_tarjeta_rechazada` ("Revisa tu tarjeta de propiedad · Abre Ride para ver qué corregir."), canal `avisos`. Una tarjeta suelta también manda push a los administradores (`identidad_por_revisar`; cambio del 2026-12-25, RF-18). | Mismo criterio que D-17: la 1.0.13 ya abre los `identidad_*`. | Canal nuevo. |
| D-31 | **Pérdida por cambios del perfil** (disparador; RF-40, versión vieja o app modificada): una tarjeta aprobada de tipo `t` se pierde si `vehiculos.{t}` desaparece, si `vehiculos.{t}.placa` normalizada deja de ser la aprobada, o si `t` es el tipo en uso y la placa de la raíz deja de ser la aprobada. Un perfil sin `vehiculos` cuenta con la raíz. Una tarjeta **en revisión** solo se descarta si se borra su vehículo; si cambia su placa, sigue en revisión y, aprobada, no da la marca (la placa del perfil ya no coincide). Pura, en `tarjetas.js`, con sus pruebas. | Spec Definiciones, RF-40 y casos límite. | Descartar también la que está en revisión al cambiar la placa (no lo pide la spec). |
| D-32 | **"Quitar conductor"** (función y panel anterior): además de D-10/D-11, borra `tarjetas` entero (aprobadas y en revisión), `tarjetaEnUso = false`, `tarjetaSueltaDesde` fuera, y después la carpeta `tarjetas/{uid}/`. `quitarActivacion` devuelve cambios también si solo hay tarjetas que quitar. | RF-35 y CA-24 ("sin aprobación ni tarjetas"): para volver a conducir necesita otro registro con tarjeta. | Dejar las que están en revisión (quedarían en la lista de una cuenta ya cliente). |
| D-33 | **Captura (app):** `image_picker` con `ImageSource.camera` y cámara trasera, igual que las capturas de la 002 (`image_picker` 1.2.4 en `pubspec.lock`; en Android e iOS abre la cámara del sistema, sin galería). El marco guía va en la pantalla previa a cada foto y la vista previa muestra la foto en el formato de la tarjeta con "Repetir" (pregunta 1). Data: `VehicleCardService` (nuevo, `data/services/vehicle_card/`) sube las dos fotos y llama a `tarjetaEnviar`; lo usa `UserRepositoryFirebase` (lado del conductor: `registerDriver`, `saveVehicle`, `submitCard`). Las decisiones del administrador van en `IdentityService`/`IdentityRepository`, que ya llevan la cola de revisión. | Reutiliza lo de la 002 sin dependencias; un repositorio por recurso: el vehículo ya vive en `UserRepository` y la cola en `IdentityRepository`. | Paquete `camera` (dependencia nueva, pregunta 1). Un `VehicleCardRepository` (duplicaría la escritura del vehículo y la cola). |
| D-34 | **Sin casilla en el servidor (respuesta 31, RF-12, CA-31):** se borran `revisarMayoria`, `VERSION_SIN_CASILLA` y su export de `functions/identidad.js`, su llamada en `enviar` y el mensaje `sin_mayoria` de `MENSAJES_IDENTIDAD` (`index.js`). `autorizar(version, ahora)` guarda solo `{version, en}`; `identidadAutorizar` ya no lee `mayorDeEdad` (si una compilación de prueba lo manda, se ignora). Con el `set` con `merge` de hoy, un `autorizacion.mayorDeEdad` ya guardado se queda sin uso y se va al retirar la autorización. | Causa probable del error que vio el usuario (2026-12-24): con rol de cliente, la app vuelve a pedir la casilla a quien autorizó sin ella, y el servidor rechaza con `sin_mayoria`. Sin confirmar: el texto que contó ("solo se puede validar conductor") se parece más a `no_validable` ("Solo una cuenta de cliente o de conductor…", rol que no es cliente ni conductor en `usuarios`); si tras T11-T12 la prueba de CA-31 en el teléfono repite ese error, se revisa `rolCuenta` con el perfil de esa cuenta antes de seguir. Sin la comprobación, cualquier autorización vigente vale con los dos roles. | Dejar `revisarMayoria` aceptando todo (código muerto). Seguir guardando `mayorDeEdad: false` (un dato que nadie lee). |
| D-35 | **Sin casilla en la app:** `IdentityService.consent(version)` y `IdentityRepository.consent(version)` sin `adult` (la llamada manda solo `{version}`); se borran `DriverStatus.consentedAsAdult` y su lectura en `DriverStatusFirestoreService`; en el VM se borran `adult`/`setAdult`, `consented = _consentOverride ?? _driver?.consented ?? false` y `_consent` autoriza sin condición. La pantalla pierde `_AdultCheck` y "Autorizo y continuar" se activa siempre (bloqueado solo mientras corre). `identityConsentVersion = '2026-12-24'` (texto nuevo, sin la casilla). | RF-12: nadie declara la edad, con ningún rol, y nadie autoriza otra vez. | Conservar `consentedAsAdult` en el modelo "por si vuelve la casilla" (no lo pide nadie). |
| D-36 | **Nota tras el globo (RF-37, CA-32):** la decide la pantalla del inicio, que ya lleva el globo (`_pickupHint`, su temporizador y `_welcomeDone`). Un campo nuevo `_checkingPickupHint` (true desde que `_maybeShowPickupHint` pasa sus condiciones hasta que `takePickupHint` responde) y la nota sale solo si `_welcomeDone && _pickupHint == null && !_checkingPickupHint`. Así: con globo, sale cuando se cierra (solo, con la X o al tocar la dirección); sin globo ese día o sin dirección, en cuanto termina la entrada; si el globo aparece después (dirección tardía, otro día al volver), se oculta mientras está. El `Selector` de la nota no cambia; se envuelve en esa condición. La bienvenida y el recorrido ya terminan antes de `_welcomeDone`. | Una condición, sin estado nuevo en el VM ni en la sesión; el globo es tiempo de pantalla, no lógica de negocio, y ya vive ahí. | Pasar globo y nota al VM (más cambio para el mismo resultado). Retrasar la nota un tiempo fijo (sale a la vez si el globo llega tarde). |
| D-37 | **Conductor validado sin aviso (RF-31, CA-17):** sin cambio de código: `identityAlert` ya es `null` con `verified` o mientras carga. Se fijan con pruebas el caso "validada en modo cliente (rol al decidir cliente, sin aprobación ni registro) que pasa a modo conductor" y el de "cargando". | Ya cumple; falta que una prueba lo impida romper. | — |

## 4. Datos
**`conductores_estado/{uid}`** (solo el servidor; `allow write: if false` no cambia). Nuevos, autorizados
el 2026-12-23:
- `tarjetas.{carro|moto}` = `{estado: 'en_revision'|'aprobada'|'rechazada', envioId, placa (la
  enviada; aprobada = la aprobada), frente, reverso (rutas; null tras borrar), enviadoEn, conRegistro,
  rechazo {motivo, por, en} | null, decididoPor, decididoEn}`.
- `tarjetaEnUso` (bool, D-18) y `tarjetaSueltaDesde` (fecha o ausente, D-27).
- `registro.origen` (`'app'`/`'perfil'`) y `registro.tarjeta` (tipo o null).
- Siguen los de T1 a T6: `activadoEn`, `registro.*`, `activacionQuitada` (orígenes `quitar_conductor`
  y `panel_anterior`; ya no `limpieza`), `rolCuenta`, `autorizacion.mayorDeEdad`.

**`config/comision`:** `exigirTarjeta`, `exigirTarjetaPor`, `exigirTarjetaEn` (D-20). **`config/clientes`:**
como en T3/T4.

**`usuarios/{uid}`:** sin campos nuevos. Con la versión nueva, "Ser conductor" y el vehículo nuevo o la
placa nueva los escribe `tarjetaEnviar` (mismos campos y valores). `solicitudConductor = false` al
rechazar un registro (también por D-29). "Quitar conductor" desde el servidor.

**Storage:** `tarjetas/{uid}/{envioId}/{frente,reverso}.jpg` (D-25). Las carpetas de la 002, sin cambios
(el cliente ya sube sus capturas a `validaciones/{uid}/`, que es por uid).

**Índices:** el de `registro.pendiente` (T4, hecho). Nada más: `tarjetaSueltaDesde` y `activadoEn != null`
usan índices automáticos de un campo.

**Borrado de las fotos de tarjetas (D-26):**
| Caso | Dónde | Qué se borra |
|---|---|---|
| Rechazo de tarjeta suelta | `tarjetaDecidir` | `tarjetas/{uid}/{envioId}/` del envío rechazado |
| Rechazo del registro (sin fotos o "por los datos" con fotos) | `registroDecidir`, `identidadDecidir` (D-29) | la carpeta del envío de la tarjeta del registro |
| Placa cambiada o vehículo nuevo del mismo tipo por la app | `tarjetaEnviar` | la carpeta de la tarjeta aprobada anterior de ese tipo |
| "Ser conductor" con fotos nuevas y una suelta en revisión de ese tipo (respuesta 25) | `tarjetaEnviar` | la carpeta de la suelta reemplazada |
| Placa cambiada o vehículo borrado por otro camino | disparador de `usuarios` (D-31) | la carpeta de la tarjeta que pierde la aprobación (y la en revisión si se borra el vehículo) |
| "Quitar conductor" (función o panel anterior) | `quitarConductor`, disparador | `tarjetas/{uid}/` entera |
| Cuenta eliminada | `onCuentaEliminada` | `tarjetas/{uid}/` entera (con las carpetas de la 002) |
| Fotos sin envío registrado | `tareasCada30Min` | archivos sin `registrado` con más de 1 h |

## 5. Reglas y presupuesto de lecturas (`get`/`exists`, máximo 10)
| Rama | Hoy (T4) | Con la tarjeta |
|---|---|---|
| Crear solicitud (llave 2 + identidad 2) | 4 | 4 |
| Leer abierta, desde la entrada en vigor (comisión 2 + `puedeRecibir` 2 + admin 1) | 5 | 5 |
| Conductor ajeno suma una vista, desde la entrada en vigor (comisión 2 + `puedeRecibir` 2) | 4 | 4 |
| **Peor caso:** dueño acepta una contraoferta y cambia la ruta, antes del fin de la membresía (comisión 2 + membresía 1 + pausa 2 + llave 2 + identidad 2) | 9 | 9 |
| Lo mismo tras el fin de la membresía (comisión 2 + `puedeRecibir` del conductor 2 + llave 2 + identidad 2) | 8 | 8 |
| Presencia (comisión 2 + `puedeRecibir` 2) | 4 | 4 |
| Terminal (calificar) | 0 | 0 |

La tarjeta no suma: la exigencia viaja en `c` (ya leído) y la marca está en el `conductores_estado` que
`puedeRecibir` ya lee. Las pruebas de reglas mantienen el peor caso de 9 con la exigencia encendida.

**`storage.rules`:** bloque nuevo `match /tarjetas/{uid}/{envioId}/{fileName}` (D-25):
`read` dueño o `esAdmin()`; `create` dueño, `resource == null`, `fileName in ['frente.jpg',
'reverso.jpg']`, `< 5 MB`, `image/.*`, `!('registrado' in request.resource.metadata)`;
`update, delete: if false`.

## 6. Funciones
**Lógica pura (`node --test`):**
- `tarjetas.js` (nuevo): `normalizarPlaca`, `placaDe(perfil, tipo)`, `tarjetaEnUso(perfil, tarjetas)`,
  `envioTarjeta(estado, perfil, {envioId, tipo, registro, vehiculo, enUso}, ahora)` → `{estado, perfil,
  borrar, reutiliza}` o fallo (`tarjeta_en_revision`, `tarjeta_cambiada`, `sin_vehiculo`, `argumento`,
  `no_validable`); con `reutiliza` la función no comprueba ni marca archivos (D-23),
  `decidirTarjeta(estado, perfil, {tipo, envioId, decision, motivo, por}, ahora)` (primera gana:
  `ya_resuelto`), `porDecisionDeRegistro(estado, perfil, {aprobado, rechazado, tarjetaVista, motivo, por},
  ahora)` (D-19, D-29), `perdidasPorPerfil(antes, despues, tarjetas)` (D-31), `sueltaDesde(tarjetas)`,
  `huerfanas(archivos, ahora)` (D-25), `rutasTarjeta(uid, envioId)` y `aviso(tipo, {vehiculo})` (D-30).
- `condicion_conductor.js`: D-21; `CASOS` con `config` opcional y casos nuevos: aprobado sin marca con la
  exigencia (no recibe, no acepta, motivo `tarjeta`, en la previa tampoco acepta), con la marca (sí),
  sin la exigencia (como hoy). Solo funciones: marca puesta y placa del perfil distinta (`tarjeta`).
- `comisiones.js`: pasa `config` a `puedeRecibir` en `debeSalir`, `pierdeRecibir`, `presenciasAQuitar`.
- `registro_conductor.js`: `cambiosPorEnvio(estado, ahora, origen)`; `quitarActivacion` con tarjetas
  (D-32); `decidirRegistro` sin cambios de forma (la tarjeta la decide `porDecisionDeRegistro`); fuera
  `criterioLimpieza`.
- `identidad.js`: D-29 en `decidir`; `carpetasABorrar(uid, {conFotoAprobada})` añade `tarjetas/{uid}/`
  al eliminar la cuenta.

**`index.js` y `asignacion.js`:**
- Nuevas: `tarjetaEnviar` (D-23; `timeoutSeconds: 30`), `tarjetaDecidir({uid, tipo, envioId, decision,
  motivo})` (administrador; aviso al usuario), `cambiarExigenciaTarjeta({encender})` (D-20).
- Cambian: `identidadDecidir` y `registroDecidir` (`tarjetaVista`, D-19; D-29; borrado; marca),
  `quitarConductor` y `onCuentaEliminada` (D-32, D-26), `onUsuarioConductorCambiado` (D-24, D-31,
  marca; sin lecturas si no cambian `placa`, `tipoVehiculo` ni `vehiculos`), `onConductorEstadoCambiado`
  (el filtro barato deja pasar también un `tarjetaEnUso` que deja de ser true; después lee la
  configuración como hoy), `activarEntradaEnVigor` (helper de presencias compartido con D-20),
  `tareasCada30Min` (parte "tarjetas", D-25), `aceptar`, `contraofertar`, `aceptarOferta` (D-21).
- Códigos nuevos en `MENSAJES_IDENTIDAD`: `tarjeta_en_revision` ("Ya hay una tarjeta en revisión para
  este vehículo."), `sin_tarjeta` ("Toma las dos fotos de la tarjeta de propiedad."), `sin_vehiculo`
  ("Registra primero el vehículo."), `tarjeta_cambiada` ("Tu tarjeta de propiedad cambió. Toma las
  fotos de nuevo."). `MENSAJES` de `asignacion.js`: `tarjeta`.
- Se borra: `revisarActivaciones` y `LOTE_LIMPIEZA` (T1).
- RF-28 sigue por diseño: los clientes no tienen `activadoEn` ni `tarjetas`; el contador de RF-41 parte
  de `activadoEn != null`.

## 7. App
**Domain**
- `vehicle_card.dart` (nuevo): `CardState {none, inReview, approved, rejected}`, `VehicleCard {type,
  plate, state, rejection, submittedAt, submissionId, frontPath, backPath, withRegistration}`,
  `CardPhotos {front, back}` (bytes).
- `driver_status.dart`: `cards` (por tipo), `cardInUse`, `canReceive(now, {requiresCard = false})`,
  `registration.hasCard`; `CommissionProgram.requiresCard`. Fuera la limpieza.
- `identity_review.dart`: `IdentityReview` con `card` (tarjeta suelta o la del registro) y
  `isCard`; `role` = conductor para registros y tarjetas; `ReviewFilter` sin cambios de forma.

**Data** (ningún repositorio nuevo)
- `VehicleCardService` (nuevo): sube `frente.jpg` y `reverso.jpg` a `tarjetas/{uid}/{envioId}/`
  (comprimidas, `image/jpeg`, timeout) y llama a `tarjetaEnviar`. Solo `data/services` importa
  Firebase (`arquitectura_capas_test`).
- `UserRepository`: `registerDriver(uid, vehicle, card)` y `saveVehicle(uid, vehicle, inUse:, card:)`
  (con `card` = placa nueva o vehículo nuevo: por la función, D-24), `submitCard(uid, type, card)`
  (tarjeta suelta). `registerDriver` acepta `card` o el `submissionId` de una tarjeta suelta (o
  aprobada) de ese tipo con la misma placa: entonces no sube fotos y llama a `tarjetaEnviar` con ese
  `envioId` (D-23); con `tarjeta_cambiada`, la pantalla pide las fotos. `UserFirestoreService.registerDriver` queda sin uso desde la app nueva y se borra
  (su valor de campos vive en la función, con una prueba de contrato en `functions/`).
- `IdentityService`/`IdentityRepository`: tercera consulta de `watchPending`, `approve(..., cardSeen)`,
  `approveRegistration(uid, cardSeen)`, `approveCard`, `rejectCard`, enlaces de las fotos de la tarjeta.
- `DriverStatusFirestoreService`/repositorio: parse de `tarjetas`, `tarjetaEnUso`, `exigirTarjeta`;
  `watchMissingCards()` (D-27), `setCardRequirement(bool)`; fuera la limpieza.
- Fakes: `fake_{driver_status,identity,user}_repository.dart`.

**UI** (Reglas de pantallas y Estándar visual "Negro y ámbar, forma Suave" en todas; textos de RF-25)
- Cliente: `confirm_trip/` diálogo de RF-7 (sustituye la línea provisional); `client_home/` nota fija
  de RF-37 (`identity_note.dart`, nuevo) con las cuatro variantes y la llave; `identity_validation/`
  textos por rol y casilla; `account/` filas "Validar identidad", "Registro de conductor" y "Tarjeta
  de propiedad", cambiar foto (RF-22, RF-24); `routing/notification_tap_handler.dart` (avisos nuevos).
- Tarjeta: `vehicle_card/` (nuevo): captura frente y reverso con guía, vista previa y "Repetir"; en modo
  "suelta" envía; en "Ser conductor" y "Mis vehículos" devuelve las fotos a quien envía.
- Conductor: `driver_registration/` (tarjeta obligatoria para enviar, salvo una suelta o aprobada de
  ese tipo con la misma placa, que se muestra como "Tarjeta de propiedad ya enviada" sin cámara; al
  cambiar tipo o placa vuelve a pedir las fotos; lo escrito se conserva si falla), `vehicles/` (diálogo de RF-40 y envío con la tarjeta; "Cancelar" no guarda),
  `identity_validation/widgets/identity_status_banner.dart` y `driver_home/` (avisos del registro y de
  la tarjeta por exigencia y fase, rechazo `tarjeta`), `account/` ("Mi saldo" con validado y aprobado).
- Administrador: `admin_home/` ("N clientes por validar", "N tarjetas por revisar"), `admin_identity/`
  (filtro, etiquetas, revisión de fotos con registro y tarjeta, `admin_vehicle_review_screen.dart`
  nuevo para registro sin fotos y tarjeta suelta), `admin_settings/` (llave, exigencia de tarjeta con
  "N conductores sin tarjeta aprobada"), `admin_driver/` (error de "Quitar conductor").

## 8. Archivos
**Crear**
- `functions/tarjetas.js`, `functions/tarjetas.test.js`
- `lib/domain/models/vehicle_card.dart`
- `lib/data/services/vehicle_card/vehicle_card_service.dart`
- `lib/ui/vehicle_card/view_models/vehicle_card_view_model.dart`,
  `lib/ui/vehicle_card/widgets/vehicle_card_screen.dart`
- `lib/ui/client_home/widgets/identity_note.dart`
- `lib/ui/confirm_trip/widgets/identity_required_dialog.dart`
- `lib/ui/admin_identity/widgets/admin_vehicle_review_screen.dart`
- Pruebas: `test/data/services/vehicle_card/vehicle_card_service_test.dart`,
  `test/ui/vehicle_card/vehicle_card_view_model_test.dart`, `test/ui/client_home/identity_note_test.dart`,
  `test/ui/confirm_trip/identity_required_dialog_test.dart`,
  `test/ui/admin_identity/admin_vehicle_review_test.dart` (y las que hagan falta en carpetas de `test/`
  que ya existen).

**Modificar**
- Funciones: `functions/{condicion_conductor,comisiones,identidad,registro_conductor,asignacion,index}.js`
  y sus pruebas `functions/{condicion_conductor,comisiones,identidad,registro_conductor,asignacion}.test.js`,
  `functions/asignacion.emulador.js`.
- Reglas ⚠: `firestore.rules`, `storage.rules`, `rules-tests/comision_identidad.test.js`,
  `rules-tests/storage.test.js`.
- Domain: `lib/domain/models/{driver_status,identity_review}.dart`.
- Data: `lib/data/services/{user/user_firestore_service,identity/identity_service,driver_status/driver_status_firestore_service}.dart`,
  `lib/data/repositories/user/user_repository{,_firebase}.dart`,
  `lib/data/repositories/identity/identity_repository{,_firebase}.dart`,
  `lib/data/repositories/driver_status/driver_status_repository{,_firebase}.dart`,
  `lib/config/dependencies.dart`, `testing/fakes/fake_{driver_status,identity,user}_repository.dart`.
- UI: `lib/ui/confirm_trip/{view_models/confirm_trip_view_model,widgets/confirm_trip_submit_bar}.dart`,
  `lib/ui/client_home/{view_models/client_home_view_model,widgets/client_home_screen}.dart`,
  `lib/ui/identity_validation/{view_models/identity_validation_view_model,widgets/identity_validation_screen,widgets/identity_status_banner}.dart`,
  `lib/ui/account/{view_models/account_view_model,view_models/edit_profile_view_model,widgets/account_screen,widgets/account_options,widgets/edit_profile_screen}.dart`,
  `lib/ui/driver_registration/{view_models/driver_registration_view_model,widgets/driver_registration_screen}.dart`,
  `lib/ui/vehicles/{view_models/vehicles_view_model,widgets/vehicles_screen}.dart`,
  `lib/ui/driver_home/{view_models/driver_home_view_model,widgets/driver_home_dialogs}.dart`,
  `lib/ui/admin_home/{view_models/admin_home_view_model,widgets/pending_list}.dart`,
  `lib/ui/admin_identity/{view_models/admin_identity_view_model,widgets/admin_identity_list_view,widgets/admin_identity_review_screen}.dart`,
  `lib/ui/admin_settings/{view_models/admin_settings_view_model,widgets/admin_settings_screen}.dart`,
  `lib/ui/admin_driver/widgets/admin_driver_screen.dart`, `lib/routing/{app_routes,notification_tap_handler}.dart`,
  `lib/core/constants/rutas_app.dart` (ruta de la tarjeta); sus pruebas en `test/`.
- ⚠ `ios/Runner/Info.plist` (texto del permiso de cámara de RF-25).
- Cierre: `AGENTS.md` (árbol), `MEMORY.md`.

**Eliminar (autorizado 2026-12-23, respuesta 22)** — la tarea T1:
| Archivo | Entero o en parte | Qué |
|---|---|---|
| `test/data/repositories/driver_status/driver_status_repository_firebase_test.dart` | **entero** | solo prueba la limpieza |
| `functions/registro_conductor.js` | en parte | `criterioLimpieza` y su export; "limpieza" en los comentarios (D-12, `quitarActivacion`) |
| `functions/registro_conductor.test.js` | en parte | su import, las pruebas "criterio estricto de la limpieza: los seis tipos de CA-25" y "la limpieza no mira tipoUsuario ni solicitudConductor; sin perfil, quita"; en la de `quitarActivacion`, origen `limpieza` → `quitar_conductor` |
| `functions/index.js` | en parte | `LOTE_LIMPIEZA`, `exports.revisarActivaciones`, RF-36 en el comentario de la sección |
| `functions/asignacion.emulador.js` | en parte | import de `revisarActivaciones`, su entrada en "004: las invocables nuevas rechazan…", la prueba "004: limpieza, vista previa…" |
| `lib/domain/models/driver_status.dart` | en parte | `CleanupReason`, `ActivationCleanupAccount`; `limpieza` en el comentario de `ActivationRemoval` |
| `lib/data/services/driver_status/driver_status_firestore_service.dart` | en parte | `previewActivationCleanup`, `runActivationCleanup`, `_cleanup` |
| `lib/data/repositories/driver_status/driver_status_repository{,_firebase}.dart` | en parte | los dos métodos de la limpieza |
| `testing/fakes/fake_driver_status_repository.dart` | en parte | `cleanup`, `cleanupRuns`, los dos métodos y la mención en `error` |
| `test/data/services/driver_status/driver_status_firestore_service_test.dart` | en parte | el grupo "limpieza de activaciones (RF-36)" |

Además, sin ser limpieza: `UserFirestoreService.registerDriver` (en parte, D-24) en T5. Ningún otro
archivo se elimina.

## 9. Qué se reutiliza
Flujo, pantallas, VM y revisión de la 002; `identidad*`, `conCodigo`, `exigirAdmin`, `avisarConductor`,
`borrarCarpetas`, `rutasEnvio` (formato del `envioId`); `asignacion.js` (lecturas de la transacción);
`presenciasAQuitar`; la cola unida de `watchPending`; `_vehicleFields` como contrato de campos (lo
replica la función con una prueba); `pickVehiclePhoto`/`validateVehicle` de `ui/core/vehicle_form.dart`;
la captura con `image_picker` de `identity_validation_view_model.dart`; el diálogo de sin conexión de
"Detalle de la solicitud".

## 10. Permisos (autorizados por el usuario el 2026-12-23 al aprobar la spec)
1. `firestore.rules`: lo de T4 (hecho) + D-22. Índice: el de T4 (hecho), ninguno nuevo.
2. `storage.rules`: la carpeta `tarjetas/` (D-25).
3. Interruptor "Exigir tarjeta" en `config/comision` (D-20); `config/` sigue con `allow write: if false`.
4. Formato de `conductores_estado`: sección 4. `usuarios`: sin campos nuevos; "Ser conductor" y el
   vehículo por la función (D-23, D-24). `solicitudes`: sin cambios.
5. Funciones nuevas o cambiadas que escriben en producción: sección 6, con la parte nueva de
   `tareasCada30Min` (borrado de fotos sin envío).
6. Borrar el código de la limpieza: sección 8 (T1).
7. `ios/Runner/Info.plist`: texto del permiso de cámara.
Sin dependencias nuevas (salvo que la pregunta 1 elija `camera`), sin canales nuevos.

## 11. Orden de publicación (lo hace el usuario; nada se despliega desde aquí)
0. 1.0.13 al 100 % y su versión mínima subida. Solo leyendo: todo `conductores_estado` con `identidad ==
   'validada'` de un conductor aprobado en la 002 tiene `activadoEn`. Mejor con "Terminar membresías"
   hecho (la rama de la membresía no mira la tarjeta). Etiqueta de git de reglas y funciones de la
   1.0.13 para volver atrás.
1. En la misma sesión, con las dos exigencias sin valor: índice (T4) → `firestore.rules` →
   `storage.rules` → funciones de la 004. No hay función que borrar (`revisarActivaciones` nunca se
   publicó). Revisar en los registros que los conductores aprobados siguen recibiendo y aceptando
   (CA-23). Los administradores actualizan su app antes que nadie.
2. Cuentas de revisión (una validada por la app, otra sin validar). 3. Abogado, política de privacidad,
   "Data safety", "App Privacy" y notas de revisión (fotos de clientes y tarjetas).
4. Enviar la versión nueva y liberarla (escalonada si se quiere), con las dos exigencias apagadas.
   Opcional: las dos promociones de aviso.
5. Al 100 % en las dos tiendas, en hora de poca demanda y con administradores disponibles:
   `update_title`, `update_message`, `minimum_required_version` = versión nueva y, **en el mismo paso,
   "Exigir tarjeta de propiedad"** en Configuración. Nunca antes.
6. Unas 6 h después como mínimo (mejor otro día): "Exigir validación a clientes".
7. Atender primero las tarjetas (filtro Conductores) y seguir "N conductores sin tarjeta aprobada".
8. Si una lista se desborda: apagar la exigencia que toque. Todo se puede deshacer; volver atrás en el
   paso 1 = desplegar la etiqueta del paso 0.

## 12. Riesgos
- R-1 (alto) Tocar `puedeRecibir`/`puedeAceptar` y las reglas afecta a los conductores en producción.
  Mitigan: exigencia sin valor = como hoy, los `CASOS` compartidos, CA-23 con la 1.0.13 y la etiqueta.
- R-2 Presupuesto de lecturas: 9 de 10 en el peor caso, sin cambio (sección 5); prueba explícita.
- R-3 Pruebas con la llave o la exigencia de tarjeta **encendidas** en dispositivo usan Firebase de
  producción: la de tarjeta solo tras el paso 5, la llave solo tras el paso 6. Antes, en automático.
- R-4 La marca se recalcula en unos segundos tras un cambio de placa por otro camino: puede ver
  abiertas (desde la entrada en vigor) pero no aceptar (D-21). Aceptado en la spec.
- R-5 El disparador distingue el registro de la función por la hora del commit (D-24): una prueba de
  emulador lo fija; si fallara, el registro de la función se anotaría como "sin tarjeta" (visible en
  la revisión, no deja trabajar a nadie de más).
- R-6 Una foto que no se pudo borrar tras decidir queda hasta eliminar la cuenta (queda en el
  registro de la función). El barrido solo cubre las nunca registradas (D-25).
- R-7 Lista de pendientes y conductores aprobados en memoria del panel (D-14, D-27, `ponytail:`).
- R-8 Panel 1.0.13: no ve tarjetas (quedan sueltas, D-19); "Quitar conductor" con `solicitudConductor`
  ya en false y `tipoUsuario` ya en cliente no se detecta (aceptado). Su historial muestra las
  decisiones de tarjeta como de identidad (D-28).
- R-9 Marco guía con la cámara del sistema (D-33, pregunta 1).
- R-10 Legal y tiendas (abogado, 5.1.1, declaraciones, tarjetas con datos del propietario): CA-22.

## 13. Pruebas
**Automáticas** (primero las pruebas, en cada tarea):
- `cd functions && npm test`: CA-9, CA-10, CA-14, CA-24, CA-26 a CA-29, CA-31, CA-33, CA-34 (barrido),
  CA-35 (no administrador, `onConfigComisionEscrita` sin cambios), CA-37, CA-38.
- `cd functions && npm run test:emulador`: `tarjetaEnviar` todo o nada (sin fotos, fotos de otro,
  otra en revisión, fallo a mitad, reenvío con la suelta: misma placa sin fotos, otra placa con
  fotos nuevas y borrado de la suelta, suelta rechazada), registro de la función no pisado por el disparador (D-24), pérdida
  por placa y vehículo borrado, `quitarConductor` con tarjetas, aceptar con la exigencia y placa
  distinta, presencias al encender la exigencia.
- `cd rules-tests && npm test`: CA-1, CA-10 y CA-35 vía `CASOS` (exigencia apagada, sin valor y
  encendida; fase previa ve abiertas), CA-13 (nadie escribe `tarjetas`, `tarjetaEnUso` ni
  `config/comision`), CA-34 (Storage `tarjetas/`), peor caso de 9 con la exigencia encendida.
- `flutter analyze && flutter test`: modelos y parse, `VehicleCardService` (rutas, orden subir →
  función, sin red), repositorios, VMs y widgets de la nota (CA-32), el diálogo (CA-2), "Ser
  conductor" sin tarjeta no envía, "Mis vehículos" con "Cancelar" no guarda, avisos del conductor por
  exigencia y fase, panel y Configuración. `test/arquitectura_capas_test.dart` en verde.

**En dispositivo** (Android e iPhone reales, cuentas de prueba; CA-19 en claro, oscuro, letra grande,
teléfono pequeño, grande y tablet):
- Con las dos exigencias apagadas (seguro en producción): CA-4, CA-6 a CA-9, CA-11, CA-17, CA-24,
  CA-30, CA-32 (variantes de llave apagada), CA-34 (captura, sin permiso, sin red), CA-36 (aviso y
  envío de tarjeta con la exigencia apagada), CA-37 ("Cancelar" y placa nueva), "Quitar conductor".
- CA-23 con un teléfono en la 1.0.13 contra reglas y funciones nuevas (también un panel 1.0.13 que
  aprueba fotos con tarjeta: queda suelta).
- Tras el paso 5: con la exigencia de tarjeta encendida, CA-35 en vivo y CA-36/CA-37 encendida.
- Tras el paso 6 (pregunta 3 del plan anterior): CA-2, CA-3, CA-5, CA-15 en vivo y CA-20.
- CA-16 y CA-18 en el orden de publicación; CA-22 fuera del código.

## 14. Preguntas para el usuario
1. **Marco guía de la tarjeta (RF-39).** La cámara de la 002 (`image_picker`) abre la cámara del
   sistema, que no deja dibujar un marco encima. Propuesta (sin dependencias): antes de cada foto, una
   pantalla con el marco y cómo encuadrar; después, la vista previa en el formato de la tarjeta con
   "Repetir". Alternativa: el paquete `camera`, con el marco sobre la imagen en vivo, que es una
   dependencia nueva (y más código de cámara). ¿Cuál?

## 15. Cobertura
| RF | Tareas |
|---|---|
| 1, 2, 3 | hechas (T3, T4 viejas), T9 (Configuración) |
| 4, 30 | hechas (T4, T5 viejas) |
| 5, 6, 7, 8, 9, 10 | hechas (T5 vieja), T6 |
| 11, 12, 13, 14 | hechas (T2, T3 viejas), T6, T9 |
| 15, 16, 20 | T2, T3, T9 |
| 17, 18 | T5, T9 |
| 19, 21, 28 | T2, T3, T4, T8 |
| 22, 23, 24, 31 | hechas, T6 |
| 25 | T2 (avisos), T6, T7, T8, T9 |
| 26, 27 | T3, T4 |
| 29, 34 | T10 |
| 32, 33 | T2, T3, T5, T7, T8, T9 |
| 35 | T2, T3, T9 |
| 36 | T1 |
| 37 | T6 |
| 38 | T2, T3, T4, T5, T9 |
| 39 | T2, T3, T4, T5, T7, T9 |
| 40 | T2, T3, T5, T8 |
| 41 | T3, T5, T8, T9 |

## 16. Pendiente para T3 o la siguiente tarea de funciones (2026-12-23)
Dos ajustes que llegan con el código de T2 ya escrito (`tarjetas.js`, avisos):
1. **Reenvío con tarjeta suelta (D-23, respuesta 25, CA-38).** En `envioTarjeta` y `tarjetaEnviar`:
   - con `registro: true` y `envioId == tarjetas.{tipo}.envioId`: si esa tarjeta está `en_revision`
     con `conRegistro: false` o `aprobada`, y su `placa` es `normalizarPlaca(vehiculo.placa)`,
     devolver `reutiliza: true`, no comprobar ni marcar archivos, poner `conRegistro: true` si estaba
     en revisión (conservar `enviadoEn`), `registro.tarjeta = tipo` y recalcular
     `tarjetaSueltaDesde` (D-27) y la marca (D-18). Si está `rechazada` o la placa no coincide:
     fallo `tarjeta_cambiada`, sin escribir;
   - con `registro: true` y otro `envioId`: una suelta `en_revision` de ese tipo no da
     `tarjeta_en_revision`; se reemplaza por la nueva y su carpeta va a `borrar`;
   - sin `registro` (RF-40, RF-41) sigue `tarjeta_en_revision`;
   - `porDecisionDeRegistro`: si la tarjeta reutilizada ya estaba `aprobada`, ni aprobar ni rechazar
     el registro la tocan (solo actúa sobre una `en_revision` con `conRegistro: true`);
   - mensaje nuevo en `MENSAJES_IDENTIDAD`: `tarjeta_cambiada`;
   - pruebas: las cuatro ramas en `tarjetas.test.js` y la del emulador (sección 13).
2. **Texto del aviso de tarjeta aprobada (D-30, RF-25):** `aviso('identidad_tarjeta_aprobada')` dice
   "Tu vehículo quedó aprobado en Ride." (sin `{carro/moto}`). Hoy `functions/tarjetas.js:334` arma
   "Tu moto/carro…" y `functions/tarjetas.test.js:365-367` lo fija: cambiar los dos.

## 17. Cambios del 2026-12-24 (respuesta 31: sin casilla, nota tras el globo, conductor validado)
Spec: RF-12, RF-25, RF-31, RF-34, RF-37; CA-7, CA-17, CA-18, CA-31, CA-32. Decisiones D-34 a D-37.
Tareas T11 a T15. Sin código escrito todavía.

**Archivos** (ninguno se crea, mueve ni elimina entero)
| Archivo | Qué cambia | Decisión |
|---|---|---|
| `functions/identidad.js` | borrar `VERSION_SIN_CASILLA`, `revisarMayoria` (y export) y su llamada en `enviar`; `autorizar(version, ahora)` sin `mayorDeEdad` | D-34 |
| `functions/index.js` | `identidadAutorizar` llama `autorizar(version, ahora)`; borrar `sin_mayoria` de `MENSAJES_IDENTIDAD`; comentario de la función | D-34 |
| `functions/identidad.test.js` | `autorizar` sin mayoría; la prueba de `sin_mayoria` pasa a "acepta sin casilla" con las cuatro autorizaciones y los dos roles (CA-31); fuera las de `revisarMayoria` | D-34 |
| `lib/data/services/identity/identity_service.dart`, `lib/data/repositories/identity/identity_repository{,_firebase}.dart`, `testing/fakes/fake_identity_repository.dart` | `consent(version)` sin `adult` | D-35 |
| `lib/domain/models/driver_status.dart`, `lib/data/services/driver_status/driver_status_firestore_service.dart` | borrar `consentedAsAdult` y su lectura | D-35 |
| `lib/ui/identity_validation/view_models/identity_validation_view_model.dart` | versión `2026-12-24`; borrar `adult`/`setAdult`; `consented` y `_consent` sin casilla | D-35 |
| `lib/ui/identity_validation/widgets/identity_validation_screen.dart` | borrar `_AdultCheck` y su uso; botón sin condición; comentario de la clase | D-35 |
| `lib/ui/client_home/widgets/client_home_screen.dart` | `_checkingPickupHint` y condición de la nota | D-36 |
| Pruebas: `test/data/services/identity/identity_service_test.dart`, `test/data/services/driver_status/driver_status_firestore_service_test.dart`, `test/ui/identity_validation/{view_models/identity_validation_view_model_test,widgets/identity_validation_screen_test}.dart`, `test/ui/client_home/widgets/client_home_screen_test.dart`, `test/ui/driver_home/{view_models/driver_home_view_model_test,widgets/driver_home_screen_test}.dart` | ver T11 a T14 | — |

No cambian: `functions/asignacion.emulador.js` (su `mayorDeEdad: true` de la línea ~901 es un dato
de partida y no estorba), `identity_note.dart` (la nota y sus variantes son las mismas),
`driver_home_view_model.dart`, `account/` (la fila "Validada" en los dos modos ya la fija
`account_screen_test.dart`), `AGENTS.md` (no hay archivos nuevos).

**Permisos ("Pregunta antes" de AGENTS.md):** ninguno nuevo. Sin cambios en `firestore.rules` ni
`storage.rules` (no miran la casilla ni el rol para autorizar), sin dependencias, sin canales, sin
campos nuevos en `usuarios` ni `solicitudes`, ningún archivo eliminado. Lo único de datos:
`conductores_estado.autorizacion.mayorDeEdad` (solo servidor, nunca publicado) deja de escribirse, lo
que pide RF-12 aprobado. Lo que se borra es código dentro de archivos de la feature.

**Orden de publicación (sección 11):** no cambia. Las funciones de la 004 van con D-34 en el paso 1:
la app nueva no manda la casilla, así que **no se puede publicar la app nueva con funciones de la 004
anteriores a D-34** (un cliente que autorizó con el texto de la 002 recibiría `sin_mayoria`). Como nada
de la 004 está desplegado, basta con desplegar este código. La 1.0.13 no se entera (CA-23).

**Pruebas en el teléfono** (cuentas de prueba, llave apagada; se suman a las de T10):
- CA-31: en modo conductor, "Validar identidad" sin casilla → "Autorizo y continuar" → salir sin fotos;
  pasar a modo cliente → "Validar identidad" va directo a la foto o a las capturas, sin pedir autorizar;
  enviar las 3 fotos → "En revisión", sin error. Repetirlo empezando en modo cliente.
- CA-31 con una cuenta que ya autorizó con la casilla (compilación de prueba del 2026-12-23): envía sin
  autorizar otra vez, en los dos modos.
- CA-32: cuenta nueva → bienvenida → (recorrido) → globo "Te recogeremos aquí…" sin la nota → al
  cerrarse (8 s, la X o tocar la dirección) sale "Valida tu identidad"; el mismo día, al volver al
  inicio, la nota sale sin globo; con GPS apagado o recogida elegida a mano, la nota sale al terminar
  la entrada. Claro, oscuro, letra grande, teléfono pequeño y tablet.
- CA-17: cuenta validada como cliente → modo conductor: sin aviso ni diálogo de validar identidad (ni
  al cargar), solo "Envía tu registro de conductor"; Cuenta dice "Validada".

**Cobertura:** RF-12 → T11, T12; RF-37 → T13; RF-31 → T14; RF-25, RF-34 (textos y notas de revisión
sin la casilla) → T12, T15.
