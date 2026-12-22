# Plan conjunto 001 + 002 — Comisión con saldo prepago y validación de identidad
Estado: borrador para aprobar (2026-12-21)
Specs: `specs/001-comision-por-carrera/spec.md` y `specs/002-validacion-identidad-conductor/spec.md`
(aprobadas el 2026-12-21). Salen juntas en una versión. La 003 no se planifica aquí.
Tareas: `specs/001-comision-por-carrera/tasks.md` (001-T1…T21; T11 = cambio del 2026-12-22, sección 13;
T12…T21 = cambio del 2026-12-22, sección 14) y
`specs/002-validacion-identidad-conductor/tasks.md` (002-T1…T8). Orden global en la sección 9.

## 1. Decisiones principales (y la alternativa descartada)

| # | Decisión | Descartada y por qué |
|---|---|---|
| D-1 | **Asignar conductor solo desde el servidor.** Aceptar, enviar contraoferta y aceptar una contraoferta pasan a ser funciones invocables (`aceptarSolicitud`, `enviarContraoferta`, `aceptarContraoferta`) que hacen una transacción con el Admin SDK. Desde la entrada en vigor, las reglas rechazan toda escritura de la app que asigne conductor, cambie `conductor` o agregue o modifique `contraofertas`. | Hacerlo en reglas con `getAfter` y un documento de reserva escrito por la app: exige aritmética de saldo en reglas, que el cliente conozca el saldo del conductor (no puede leerlo) y gasta lecturas de reglas. La función resuelve en un solo sitio RF-2, RF-17, RF-55, RF-56, RF-63, RF-68 y la foto aprobada (002 RF-28). Costo: cada aceptación tarda lo que una llamada a una función (y más en arranque en frío). |
| D-2 | **Un documento por conductor, solo del servidor: `conductores_estado/{uid}`.** Guarda identidad, activación, foto aprobada, saldo, primera carrera, carrera activa y copias de `deshabilitado` y de la pausa. Las reglas leen solo ese documento (y `config/comision`) para el nivel "puede recibir". | Leer en reglas `usuarios`, `sanciones_conductores` y el estado por separado: 3-4 lecturas por evaluación y la condición repartida. Las copias tardan segundos en actualizarse (riesgo aceptado, sección 10). |
| D-3 | **La condición vive en un módulo: `functions/condicion_conductor.js`.** Lo usan las tres funciones invocables, el reparto de avisos y el borrado de presencia. Las reglas repiten solo el nivel "puede recibir", leyendo los mismos campos, y `rules-tests` recorre la misma tabla de casos que exporta ese módulo, así no pueden divergir. | Copiar la condición en Dart: la app solo la usa para mostrar (`DriverStatus`), nunca para decidir. |
| D-4 | **Fecha de asignación = marca propia del servidor** (`conductores_estado.carreraActiva.asignadaEn`, que escribe la función invocable). `'fecha de aceptacion conductor'` y `fechaAceptacionContraoferta` los sigue escribiendo el servidor con su hora, solo por compatibilidad (RF-63, segunda opción). | Exigir `request.time` en reglas: no cubre las versiones viejas que escriben sin fecha y obliga a más reglas. |
| D-5 | **Comisión pendiente (RF-68, N-A):** al aceptar, la función revisa `carreraActiva`: si esa carrera ya está completada y sin cobrar, cobra ahí mismo, en la misma transacción (idempotente); si terminó cancelada o sin respuesta, la limpia; si sigue activa, rechaza (RF-56). Si el cobro no se puede aplicar, decide como si se hubiera aplicado (resta la comisión y da la primera carrera por gastada). | Un contador de "comprometido": más campos y más casos. |
| D-6 | **Idempotencia por id de documento.** El cobro de una carrera es el movimiento `movimientos/comision_{solicitudId}` y la recarga es `movimientos/recarga_{referencia}`: crearlos en la transacción que cambia el saldo es a la vez la marca de cobrada (RF-9, RF-26). No se agrega ningún campo a `solicitudes`. | Marca `comisionCobrada` en la solicitud: cambia el formato de `solicitudes`. |
| D-7 | **Grupo de prueba antes de la entrada en vigor:** `config/comision.pruebas = { uid: Timestamp }`. Para esos uid las funciones aplican ya el modo nuevo (condición, comisión, avisos). Sirve para probar con dos teléfonos y para la revisión de Apple sin afectar a nadie (debug usa el Firebase de producción). Las reglas no lo miran: la app nueva no escribe asignaciones y antes de la entrada en vigor las reglas siguen como hoy. **Superada en lo de las reglas el 2026-12-22 por D-7b (sección 14):** la rama vieja ya no sigue "como hoy" hasta la entrada en vigor, sino hasta `finMembresia` o `entradaEnVigor`. El grupo de prueba sigue igual (solo funciones). | Probar solo en el emulador: no cubre Wompi, ni los avisos, ni la revisión de Apple. |
| D-8 | **Llave pública de Wompi en el servidor**, como secreto, junto con las demás. La función crea el enlace completo del pago. | Ponerla en la app (lo pedía la instrucción): pasar a producción obligaría a publicar otra versión y rompe RF-53. |
| D-9 | **Presencias al entrar en vigor:** `activarEntradaEnVigor` borra una vez todas las de `conductores_conectados` (nadie cumple aún el nivel de recibir). Después, el disparador de `conductores_estado` borra la de quien pierde el nivel (RF-65). **Requiere permiso.** **Superada el 2026-12-22 por D-9b (sección 14):** solo se borran las de quien no cumple el nivel de recibir. | Que la app del cliente filtre por `updatedAt >= entradaEnVigor`: más código en el mapa del cliente. Si no se aprueba el borrado, se usa esta. |
| D-10 | **Una sola tarea programada nueva, `tareasCada30Min`, que reemplaza a `expirarMembresiasVencidas`.** Antes de la entrada en vigor sigue venciendo membresías; siempre concilia recargas y cobros pendientes. Se mantienen 3 tareas (las 3 gratis de Cloud Scheduler). **Superada el 2026-12-22 por D-10b (sección 14):** vence membresías solo hasta el fin de la membresía. | Una tarea más: se cobra. |
| D-11 | Capturas con `image_picker` (`ImageSource.camera`, `preferredCameraDevice: CameraDevice.front`), sin galería; control de cara con ML Kit, que ya se usa para la foto de perfil. Sin dependencias nuevas. | Paquete `camera`: dependencia nueva y pantalla propia. |
| D-12 | `membership_text.dart` conserva su nombre: solo se le quitan `membershipText` y `expiryText`. | Renombrarlo: toca 10 imports por un nombre. |

## 2. Modelo de datos

### Colecciones nuevas (las escribe solo el servidor; las reglas niegan `write`)
**`config/comision`** (un documento). Lo lee cualquiera con sesión.
- `entradaEnVigor`: Timestamp. Lo escribe solo `activarEntradaEnVigor` con la hora del servidor y solo si no existe (RF-64).
- `porcentajeWompi` (0.0265), `cargoFijoWompi` (700), `iva` (0.19), `bonosActivos` (false): los crea y cambia el usuario en la consola (RF-62).
- `pruebas`: mapa uid → Timestamp (D-7). Lo edita el usuario en la consola.

**`conductores_estado/{uid}`**. Lo leen el dueño y los administradores.

| Campo | Escribe | Para |
|---|---|---|
| `identidad`: `sin_validar` · `en_revision` · `rechazada` · `bloqueada` · `validada` (sin documento o sin campo = `sin_validar`) | funciones de identidad, disparador de `usuarios` | 002 RF-1 a RF-3 |
| `intentosUsados`, `ultimoRechazo {tipo: fotos/datos, motivo, en}` | `identidadDecidir`, `identidadDesbloquear` | 002 RF-19 a RF-22 |
| `envio {id, enviadoEn, capturas[], referencia}` o null | `identidadEnviar`; lo limpia la decisión o el retiro | 002 RF-13, RF-24 |
| `autorizacion {version, en}` o null | `identidadAutorizar`, `identidadRetirarAutorizacion` | 002 RF-8, RF-37 |
| `activadoEn`, `fotoAprobadaUrl`, `fotoAprobadaPath`, `fotoPerfilAprobada` (la URL de `usuarios.foto` que se aprobó) | `identidadDecidir` al aprobar | 001 RF-1, 002 RF-17, RF-18, RF-28 |
| `deshabilitado`, `pausadoHasta` (copias) | disparadores de `usuarios` y `sanciones_conductores` | RF-2 |
| `saldo` (entero, pesos, ≥ 0) | cobro, recarga, ajuste | RF-4 |
| `primeraCarreraUsada`: id de solicitud o null | cobro | RF-10, RF-18 |
| `carreraActiva {id, valor, primera, asignadaEn, fallos, revisar}` o null | funciones de asignación y cobro | RF-56, RF-63, RF-68, RF-13 |
| `porRevisar`: bool (cobro sin aplicar a las 72 h) | `tareasCada30Min` | RF-13, RF-32 |

Subcolecciones (lectura: dueño y administradores):
- `movimientos/{id}`: `tipo` (`recarga`, `bono`, `comision`, `primera_carrera`, `abono_carrera_gratis` [003], `ajuste`), `monto` (con signo), `saldoResultante`, `solicitudId`, `valorCarrera`, `porcentaje`, `asumidoPorRide`, `referencia`, `motivo`, `por`, `creadoEn`. Ids fijos: `comision_{solicitudId}`, `recarga_{referencia}`; los ajustes, automáticos (RF-5, RF-9, RF-21, RF-33).
- `decisiones/{id}`: `envioId`, `decision`, `tipo`, `motivo`, `por`, `en` (002 RF-23). Sin capturas ni enlaces (RF-39).

**`recargas/{referencia}`**. La leen el conductor dueño (`conductorId == auth.uid`) y los administradores.
`conductorId`, `saldo`, `bono` (0), `montoPagar`, `montoCentavos`, `moneda` ('COP'), `porcentaje`, `cargoFijo`, `estado` (`pendiente` · `aprobada` · `rechazada` · `vencida` · `revisar`), `marcas[]` (`monto_distinto`, `segunda_transaccion`, `revertida`, `cuenta_eliminada`, `aprobada_tarde`), `transacciones {txId: estado}`, `transaccionAcreditada`, `creadoEn`, `acreditadoEn`.

### Colecciones existentes
- **`usuarios`:** sin campos nuevos. La app deja de escribir `comprobanteUrl` y `comprobanteAt`; el registro de conductor sigue escribiendo `solicitudConductor` (aviso de D3). Las reglas cierran el hueco de creación (RF-35).
- **`solicitudes`:** mismas claves. Cambia quién las escribe: `conductor{}`, `contraofertas.{uid}`, `estado: asignado`, `'fecha de aceptacion conductor'` y `fechaAceptacionContraoferta` solo los escribe el servidor (desde la entrada en vigor). `conductor.foto` es la foto aprobada. **Pregunta antes.**
- **`conductores_conectados`:** mismo formato; escribir exige el nivel de recibir (desde la entrada en vigor); el servidor borra presencias (D-9).
- **`pagos_membresia`, `sanciones_conductores`, `penalizaciones`:** sin cambios.

### Archivos (Storage)
- `validaciones/{uid}/{envioId}/{1,2,3}.jpg`: los crea el dueño una sola vez (imagen, < 5 MB); los lee solo un administrador; nadie los reemplaza ni los borra desde la app. `referencia.jpg` la copia el servidor.
- `fotos_aprobadas/{uid}/{envioId}.jpg`: la escribe solo el servidor (con token de descarga); la lee cualquiera con sesión.

## 3. Reglas (Firestore y Storage) — **Pregunta antes**
Funciones nuevas de `firestore.rules`:
- `vigente()`: `config/comision.entradaEnVigor` es timestamp y `<= request.time`.
- `puedeRecibir(uid)`: en `conductores_estado/{uid}`, `identidad == 'validada'`, `deshabilitado != true` y `pausadoHasta` ausente o vencido. Si el documento no existe, falso.

Cambios:
1. `solicitudes` lectura: abierta para conductores = `vigente() ? puedeRecibir(auth.uid) : isConductorRole()` (RF-66).
2. `solicitudes` actualización con `vigente()`:
   - Un conductor que no es el asignado solo puede `sumaVisto`, y solo si `puedeRecibir`.
   - Nadie de la app pone `estado: asignado`, cambia `conductor.id`, agrega o modifica entradas de `contraofertas` (borrarlas sí: rechazar y cambiar oferta) ni toca las dos fechas de aceptación.
   - El conductor asignado no cambia `conductor.foto|fotoUrl|photoUrl|photo|imagen` (002 RF-28).
   - Transiciones permitidas (RF-37), comparadas con los valores de `SolicitudEstado`:

     | De | A | Quién |
     |---|---|---|
     | buscando / programada | cancelado (`cancelledBy` ausente o `cliente`) | dueño |
     | buscando | buscando (cambiar oferta, vehículo, avisar) | dueño |
     | asignado | en espera | conductor asignado |
     | en espera | en camino | dueño |
     | en camino | en ruta | conductor asignado |
     | en ruta | completado | conductor asignado |
     | en espera | sin respuesta | conductor asignado |
     | asignado · en espera · en camino · en ruta | cancelado | dueño con `cancelledBy: 'cliente'` o asignado con `cancelledBy: 'conductor'` |

     La tarea 001-T3 confirma la tabla contra `trip_repository_firebase.dart`, `driver_trip_view_model.dart` (si `startRide` puede salir de `en espera`, se agrega esa fila) y el historial de git de las versiones publicadas. Cualquier otra variante (`assigned`, `completed`…) se rechaza.

     **Confirmada (001-T3, 2026-12-21)**, sin filas nuevas, contra el código actual y las versiones 1.0.7+53 (`42b8ff26`), 1.0.8 (`f93bb023`, `6818cb99`), 1.0.11+75 (`6dc73fef`) y 1.0.12+77 (`21614949`): `startRide` solo sale de `en camino` (el botón "Comenzar ruta" exige `clientReady`, que pone `en camino`; igual `waitingCanStartTrip` en las viejas); `completado` solo desde `en ruta` y solo el conductor; el cliente solo escribe `en camino` desde la espera; las cancelaciones de un viaje activo llevan siempre `cancelledBy` propio (la del conductor existe desde 1.0.11). Escribir el mismo estado no cuenta como paso. Diferencias que la tabla rechaza a propósito (solo desde la entrada en vigor): (a) en 1.0.7 y anteriores la app del **cliente** escribía `sin respuesta` al acabarse la espera (quitado el 2026-08-06); la del conductor también lo escribe, así que el viaje se cierra igual; (b) la cancelación desde "Buscando conductor" (`TripRequestFirestoreService.cancel`, y `cancelarSolicitud` en 1.0.12) no lleva `cancelledBy` y no relee el estado: si un conductor acepta un instante antes, esa escritura cae sobre `asignado` y se rechaza; el cliente ve el viaje asignado y lo cancela desde ahí. Conviene que la versión nueva escriba `cancelledBy: 'cliente'` ahí (001-T8).
   - Sin `vigente()`, todo queda exactamente como hoy (membresía y pausa).
3. `conductores_conectados`: `delete` propio siempre; `create/update` propios con `!vigente() || puedeRecibir(uid)` (RF-16: el saldo no cuenta).
4. `usuarios` `create` propio: sin `membresia`, `membresiaVence`, `membresiaDias`, `membresiaInicio`, `deshabilitado`, ni `servicioActivo` distinto de `false` (el registro escribe `servicioActivo: false`). Se aplica ya, sin esperar la entrada en vigor: solo cierra un hueco (RF-35).
5. Nuevas: `config/{id}` (leer con sesión, escribir nunca), `conductores_estado/{uid}` con `movimientos` y `decisiones` (leen el dueño y los administradores, escribir nunca), `recargas/{ref}` (lee el dueño por `conductorId` o un administrador, escribir nunca).
6. Sin cambios: `calificaciones_clientes` sigue abierta a cualquier rol de conductor (riesgo conocido, en "Fuera de alcance" de la 001).

`storage.rules`: `validaciones/{uid}/{envioId}/{archivo}` y `fotos_aprobadas/{uid}/{archivo}` como en la sección 2, con el `esAdmin()` que ya usa `comprobantes`. `usuarios/{uid}` no cambia: la foto propuesta sigue ahí; la que ve el cliente es la de `fotos_aprobadas`.

`firestore.indexes.json`: `conductores_estado (identidad ASC, envio.enviadoEn ASC)`, `recargas (conductorId ASC, creadoEn DESC)`, `recargas (estado ASC, creadoEn ASC)`, `conductores_estado (porRevisar ASC)` si la consulta lo pide.

## 4. Cloud Functions
Módulos puros nuevos, cada uno con su `*.test.js` (`node --test`, sin emulador):
- `condicion_conductor.js`: `modoNuevo(config, uid, ahora)`, `desde(config, uid)`, `puedeRecibir(estado, ahora)`, `valorPactado(solicitud)`, `comision(valor)` = `Math.round(valor / 10)`, `saldoExigido(valor)` = máx(2.000, comisión), `puedeAceptar(estado, valor, ahora, {carreraPendiente})` → `{ok, motivo, saldoExigido, saldoDisponible}`, y `CASOS` (tabla compartida con `rules-tests`).
- `comisiones.js`: `calcularCobro(estado, solicitud, ahora)` → movimiento, saldo nuevo, primera usada y lo que asume Ride (RF-7 a RF-12, RF-21, RF-44); `acreditarRecarga(estado, recarga)`; `ajuste(estado, monto, motivo)` (RF-33).
- `asignacion.js`: validaciones de las tres funciones invocables (estado abierto, valor visto = valor actual [RF-55], contraoferta vigente, condición, carrera activa) y la copia del conductor que va a la solicitud, con la foto aprobada.
- `wompi.js`: `montoAPagar(S, p, F, iva)` con redondeo hacia arriba a la centena (RF-61), `firmaIntegridad`, `urlCheckout`, `verificarEvento(body, secreto)`, `apiBase(llavePrivada)` (`prv_test_` → pruebas), `resolverTransaccion(recarga, tx)` → `acreditar` · `marcar(motivo)` · `ignorar`.
- `identidad.js`: transiciones de 002 (enviar, decidir, desbloquear, cambio de foto RF-26/31/32, retiro y cuenta eliminada).

En `index.js` (con `onCall`, `onRequest`, `onSchedule` y `defineSecret`, que ya se usan):

| Export | Tipo | Hace | RF |
|---|---|---|---|
| `aceptarSolicitud` | onCall, conductor | Transacción: config, `conductores_estado`, solicitud, carreras activas; condición; asigna, escribe `carreraActiva`, borra su presencia. Errores con `details.motivo`: `saldo` (+`saldoExigido`), `valor_cambio` (+`valorNuevo`), `no_disponible`, `no_habilitado`, `carrera_activa`. Fuera del modo nuevo: la regla de membresía de hoy. | 001 RF-2, 17, 18, 55, 56, 63, 68; 002 RF-3, 28 |
| `enviarContraoferta` | onCall, conductor | Condición con el valor de la contraoferta; escribe su entrada (foto aprobada). | 001 RF-17, 19; 002 RF-3, 28 |
| `aceptarContraoferta` | onCall, cliente dueño | Condición del conductor con ese valor; asigna como hoy `acceptOffer`. | 001 RF-17, 37 |
| `onSolicitudEstadoChangeConductor` (se modifica) | disparador | Al pasar a `completado`: cobro en transacción (D-6). Si falla, `carreraActiva.fallos++`. | RF-7 a 13, 15, 44, 67* |
| `tareasCada30Min` (reemplaza `expirarMembresiasVencidas`) | onSchedule | (a) Sin entrada en vigor: vence membresías como hoy. (b) Concilia recargas pendientes de menos de 72 h; las más viejas quedan `vencida`. (c) Liquida `carreraActiva` de carreras terminadas; a las 72 h, `porRevisar`. | RF-13, 28, 51 |
| `cotizarRecargas` | onCall, conductor | Desglose de las cinco recargas ($2.000 a $20.000) con `config/comision`. | RF-24, 61, 62 |
| `crearRecarga` | onCall, conductor activado y no deshabilitado | Crea `recargas/{ref}` y devuelve el enlace del pago con `expiration-time` de 1 h. | RF-47, 48, 54 |
| `wompiEventos` | onRequest | Verifica la firma, consulta la transacción y aplica `resolverTransaccion`. Responde 200 salvo error interno. Firma inválida: no cambia nada y queda en el registro. | RF-26, 28 a 30, 49 |
| `wompiRegreso` | onRequest | Dirección de regreso: guarda el id de la transacción si llega, la procesa igual que un evento y muestra "Vuelve a Ride". Nunca acredita sin consultar a Wompi. | RF-50, 51 |
| `ajustarSaldo` | onCall, administrador | Suma o resta con motivo; el saldo no baja de 0. | RF-33 |
| `activarEntradaEnVigor` | onCall, administrador | Escribe `entradaEnVigor` con la hora del servidor si no existe y borra las presencias (D-9). | RF-41, 64, 65 |
| `onConductorEstadoCambiado` | onDocumentWritten `conductores_estado/{uid}` | Si deja de cumplir el nivel de recibir, borra su presencia. | 001 RF-65; 002 RF-2 |
| `onUsuarioConductorCambiado` | onDocumentWritten `usuarios/{uid}` | Copia `deshabilitado`; si cambió la foto, aplica 002 RF-26/31/32. | RF-2; 002 RF-26 a 32 |
| `onSancionCambiada` | onDocumentWritten `sanciones_conductores/{uid}` | Copia `bloqueadoHasta` a `pausadoHasta`. | RF-2 |
| `identidadAutorizar`, `identidadEnviar`, `identidadRetirarAutorizacion` | onCall, conductor | 002 RF-8, 13, 24, 37 | 002 |
| `identidadDecidir`, `identidadDesbloquear` | onCall, administrador | Aprueba (activa, copia la foto a `fotos_aprobadas`, borra capturas) o rechaza; desbloquea. Avisos al conductor. | 002 RF-18 a 24, 38 |
| `onCuentaEliminada` | `firebase-functions/v1` `auth.user().onDelete` | Borra capturas y envío; conserva saldo y movimientos. | 002 RF-37; 001 RF-39 |
| `repartirSolicitud` (se modifica) | — | En modo nuevo avisa solo a quien `puedeRecibir`. | RF-16, 66; 002 RF-2 |
| `onMembresiaActivada`, `recordarMembresias` (se modifican) | — | No actúan en modo nuevo. | RF-57 |
| `onSolicitudActivacionConductor` (se modifica) | — | "Nuevo conductor por validar", sin la rama de comprobante (D3). | RF-57 |

\* RF-67 (pago por transferencia de la 003) no se construye: queda el punto donde la 003 lo agregará.

Secretos (`defineSecret`, en Secret Manager): `WOMPI_PUBLIC_KEY`, `WOMPI_PRIVATE_KEY`, `WOMPI_INTEGRITY_SECRET`, `WOMPI_EVENTS_SECRET`. Sin dependencias npm nuevas: `node:crypto` para SHA-256 y `fetch` de Node 22.

Avisos al conductor (canal general que ya existe, sin canal nuevo): `recarga_acreditada`, `identidad_aprobada`, `identidad_rechazada`, `identidad_desbloqueada`; a los administradores: `identidad_por_revisar`.

## 5. Wompi (documentación oficial vía Context7, `docs.wompi.co`)
Comprobado:
- Firma de integridad: SHA-256 de `referencia + montoEnCentavos + moneda + secretoDeIntegridad`, sin separadores.
- Web Checkout: GET `https://checkout.wompi.co/p/` con `public-key`, `currency`, `amount-in-cents`, `reference`, `signature:integrity` y opcionales `redirect-url` y `expiration-time`.
- Eventos: POST a la URL de eventos; hay que responder 200; si no, Wompi reintenta máximo 3 veces en 24 h (a los 30 min, 3 h y 24 h). Firma: SHA-256 de los valores de `signature.properties` (dentro de `data`) + `timestamp` + secreto de eventos; viene en `signature.checksum` y en el encabezado `X-Event-Checksum`.
- Consulta: `GET /v1/transactions/{id}` solo con llave privada (`Authorization: Bearer prv_…`); con la pública responde 404.
- En la API, la referencia "debe ser única por transacción".

Por comprobar en el ambiente de pruebas (001-T6, antes de dar la tarea por hecha):
1. N6: si Web Checkout deja pagar dos veces la misma referencia (reintento tras un rechazo). El diseño aguanta las dos respuestas: se acredita una vez por referencia y la segunda aprobada queda marcada.
2. Si existe una búsqueda de transacciones de pagos por referencia (la que encontré, `/transactions/{reference}`, es de pagos a terceros). Si no existe, la conciliación usa los id que llegan por evento o por `wompiRegreso`.
3. Que `redirect-url` reciba `?id=<transacción>`.
4. URL de la API de pruebas (`https://sandbox.wompi.co/v1`) y que el Web Checkout sea el mismo con llaves `pub_test_`.
5. Cómo llega una reversión o un contracargo (RF-30): estado y tipo de evento.

**Estado (001-T6, 2026-12-21): sin comprobar.** No hay llaves de pruebas en la sesión. El código
aguanta las dos respuestas de cada punto: (1) una segunda aprobada con la misma referencia queda
`segunda_transaccion`; (2) la conciliación prueba `GET /transactions?reference=` y, si no existe,
consulta los id guardados en `recargas/{ref}.transacciones`; (3) `wompiRegreso` funciona con o sin
`?id=`; (4) `apiBase` usa `https://sandbox.wompi.co/v1` con `prv_test_` y el checkout es
`https://checkout.wompi.co/p/` en los dos ambientes; (5) solo se marca `revertida` si llega `VOIDED`
de la transacción acreditada. Los comprueba el usuario con sus llaves de pruebas (paso 7) y se
anota aquí el resultado.

## 6. App (estructura objetivo)
Se reutiliza: `Command`/`Result`, `AppButton`, `appBarNeutra`, `vehicle_fare_sheet`, el control de cara de la foto de perfil, `ExternalAppsRepository` (abrir el navegador), `SupportChatRepository` (bloqueado → soporte), `fake_cloud_firestore` en las pruebas de services y `PaymentTile` para los pagos de membresía (RF-45).

Modelos nuevos (`domain/models/`, inmutables): `driver_status.dart` (`DriverStatus`, `IdentityState`, `canReceive(now)`, `requiredBalance(fare)`, `firstTripPending`, `lowBalance`; solo para mostrar), `wallet_movement.dart`, `recharge.dart` (`Recharge`, `RechargeQuote`), `identity_review.dart`. Se modifica `driver_request_exceptions.dart`: `MembershipInactiveException` → `InsufficientBalanceException(required)`, `FareChangedException(newFare)`, `DriverNotAllowedException(reason)`.

Repositorios nuevos (uno por recurso):
- `driver_status` → `conductores_estado/{uid}` + `config/comision`: `watch(uid)`, `watchProgram()`, `activateProgram()`.
- `wallet` → movimientos y recargas: `watchMovements`, `watchRecharges`, `watchCommission(uid, tripId)`, `quote()`, `createRecharge(amount)`, `adjust(...)`, `watchFlagged()`.
- `identity` → envíos y decisiones: `consent`, `uploadCapture`, `submit`, `withdraw`, `watchPending`, `watchDecisions`, `decide`, `unlock`.

Pantallas nuevas: `ui/driver_wallet/` (saldo, aviso del mínimo, cinco recargas en lista compacta con el desglose de la elegida [RF-69], "el saldo no se retira", pagos en proceso, movimientos), `ui/identity_validation/` (autorización, foto de perfil, 3 capturas, estado, motivos, bloqueado → soporte) y `ui/admin_identity/` (lista por antigüedad y revisión). Todas con las reglas de pantallas y el estándar visual de `AGENTS.md`.

Textos fijos (decisión del usuario): "Recarga saldo para aceptar nuevas solicitudes" (RF-19, con cuánto necesita y "Recargar"); el de RF-58 ("Por ser tu primera carrera no pagas comisión: cobra al cliente el valor completo"); el de RF-59 ("Para aceptar más solicitudes, recarga saldo") y RF-60 ("Necesitas al menos $2.000 de saldo, o la comisión de la carrera si es mayor").

## 7. Lista de archivos (para aprobar)

### Se CREAN
Functions: `functions/condicion_conductor.js`, `comisiones.js`, `asignacion.js`, `wompi.js`, `identidad.js`, sus `*.test.js` (5) y `functions/asignacion.emulador.js` (dos aceptaciones simultáneas, CA-34; corre con `npm run test:emulador`).
Reglas: `rules-tests/comision_identidad.test.js`.
App:
- `lib/domain/models/{driver_status,wallet_movement,recharge,identity_review}.dart`
- `lib/data/services/driver_status/driver_status_firestore_service.dart`
- `lib/data/services/wallet/wallet_service.dart`
- `lib/data/services/identity/identity_service.dart`
- `lib/data/repositories/driver_status/driver_status_repository{,_firebase}.dart`
- `lib/data/repositories/wallet/wallet_repository{,_firebase}.dart`
- `lib/data/repositories/identity/identity_repository{,_firebase}.dart`
- `lib/ui/driver_wallet/view_models/driver_wallet_view_model.dart`, `widgets/{driver_wallet_screen,wallet_movement_tile}.dart`
- `lib/ui/identity_validation/view_models/identity_validation_view_model.dart`, `widgets/{identity_validation_screen,identity_status_banner}.dart`
- `lib/ui/admin_identity/view_models/admin_identity_view_model.dart`, `widgets/{admin_identity_list_view,admin_identity_review_screen}.dart`
- `lib/ui/admin_driver/widgets/driver_account_section.dart` (saldo, movimientos, recargas, puede recibir y aceptar, ajuste)
- `lib/ui/admin_settings/view_models/admin_settings_view_model.dart`
- `testing/fakes/fake_{driver_status,wallet,identity}_repository.dart`
- Pruebas: `test/domain/models/{driver_status,wallet_movement,recharge}_test.dart`, `test/data/services/{driver_status,wallet,identity}/…_test.dart`, `test/ui/driver_wallet/…`, `test/ui/identity_validation/…`, `test/ui/admin_identity/…`.

### Se MODIFICAN
- `firestore.rules`, `storage.rules`, `firestore.indexes.json` — **Pregunta antes**
- `functions/index.js`, `functions/membresias.js` (quitar lo del comprobante si queda sin uso), `functions/package.json` (solo el script `test:emulador`)
- `rules-tests/{solicitudes,colecciones,storage}.test.js`, `rules-tests/helpers.js` (sembrar `config/comision`)
- `ios/Runner/Info.plist`: solo el texto de `NSCameraUsageDescription` — **Pregunta antes**
- Datos: `lib/config/dependencies.dart`; `lib/data/services/trip_request/{driver_request,trip_request}_firestore_service.dart` (funciones invocables); `lib/data/repositories/trip_request/trip_request_repository{,_firebase}.dart`; `lib/data/repositories/trip/trip_repository_firebase.dart` (no copiar la foto); `lib/data/services/user/{user_firestore_service,profile_image_storage_service}.dart` y `lib/data/repositories/user/user_repository{,_firebase}.dart` (quitar membresía y comprobante); `lib/data/services/managed_user/managed_user_firestore_service.dart` y `lib/data/repositories/managed_user/managed_user_repository{,_firebase}.dart`; `lib/data/services/membership/membership_firestore_service.dart` y `lib/data/repositories/membership/membership_repository{,_firebase}.dart` (solo leer `pagos_membresia`); `lib/data/repositories/trip_alerts/trip_alerts_repository{,_local}.dart`; `lib/data/services/notifications/{push_service,support_alerts_service}.dart`
- Modelos: `lib/domain/models/{driver_profile,managed_user,account_profile,driver_request_exceptions}.dart`
- Rutas: `lib/core/constants/rutas_app.dart`, `lib/routing/{app_routes,notification_tap_handler}.dart`, `lib/core/utils/notificacion_clave.dart`
- UI: `lib/ui/driver_home/view_models/driver_home_view_model.dart`, `lib/ui/driver_home/widgets/{driver_home_screen,driver_home_navigation,driver_home_dialogs,request_preview_card,counteroffer_sheet}.dart`; `lib/ui/trip_search/view_models/trip_search_view_model.dart` (error de contraoferta); `lib/ui/trip_summary/{view_models/trip_summary_view_model,widgets/trip_summary_screen}.dart` (comisión, RF-15); `lib/ui/account/view_models/{account,edit_profile,delete_account}_view_model.dart`, `lib/ui/account/widgets/{account_screen,account_navigation,account_header,edit_profile_screen,delete_account_screen}.dart`; `lib/ui/admin_home/{view_models/admin_home_view_model,widgets/admin_home_screen,widgets/pending_list,widgets/admin_navigation,widgets/admin_more_view}.dart`; `lib/ui/admin_users/{view_models/admin_users_view_model,widgets/admin_users_view,widgets/client_sheet,widgets/managed_user_tile}.dart`; `lib/ui/admin_driver/{view_models/admin_driver_view_model,widgets/admin_driver_screen}.dart`; `lib/ui/admin_settings/widgets/admin_settings_screen.dart`; `lib/ui/driver_registration/widgets/driver_registration_screen.dart` y `lib/ui/support/widgets/faqs.dart` (textos); `lib/ui/core/membership_text.dart`
- Pruebas existentes: `test/ui/admin/{admin_screens_test,admin_view_models_test}.dart`, `test/data/services/membership/membership_firestore_service_test.dart`, `test/domain/models/managed_user_test.dart`, `test/ui/driver_home/…`, `test/ui/trip_search/…`, `testing/fakes/{fake_membership,fake_user,fake_trip_request,fake_trip_alerts,fake_managed_user}_repository.dart`
- Docs al final: `AGENTS.md` (árbol "Ya migrado") y `MEMORY.md`.

### Se MUEVEN
- `lib/ui/admin_memberships/widgets/payment_tile.dart` → `lib/ui/admin_driver/widgets/payment_tile.dart` (pagos de membresía en la ficha, RF-45).

### Se ELIMINAN — **Pregunta antes**
Todos sus importadores se modifican en la misma tarea (comprobado con búsqueda de imports):
- `lib/ui/driver_activation/view_models/driver_activation_view_model.dart`, `lib/ui/driver_activation/widgets/{driver_activation_screen,activation_dialog}.dart` (los usan `driver_home_screen`, `driver_home_navigation`, `membership_screen`, `notification_tap_handler`)
- `lib/ui/admin_activation/view_models/admin_activation_view_model.dart`, `lib/ui/admin_activation/widgets/admin_activation_screen.dart` (los usa `admin_navigation`)
- `lib/ui/admin_memberships/view_models/admin_memberships_view_model.dart`, `lib/ui/admin_memberships/widgets/admin_memberships_view.dart` (los usa `admin_home_screen`)
- `lib/ui/account/widgets/{membership_card,membership_screen}.dart` (los usan `account_screen` y `account_navigation`)
- `test/ui/driver_activation/{driver_activation_screen_test,driver_activation_view_model_test}.dart`
- En `functions/index.js` se elimina el export `expirarMembresiasVencidas` (lo reemplaza `tareasCada30Min`; al publicar, la consola pide confirmar el borrado).
Se conservan `pagos_membresia` (datos), `membership_firestore_service.dart` y `membership_repository` (solo lectura) y la carpeta `comprobantes/` de Storage.

## 8. Lo que AGENTS.md obliga a preguntar (permisos)
1. **`firestore.rules`:** sección 3 completa (lectura de abiertas con el nivel de recibir, asignación solo del servidor, transiciones, foto del conductor, presencia, hueco de `usuarios`, colecciones nuevas). Tarea 001-T3.
2. **`storage.rules`:** `validaciones/` y `fotos_aprobadas/`. Tarea 002-T2.
3. **Formato de `solicitudes`:** sin claves nuevas, pero `conductor{}`, `contraofertas`, las dos fechas de aceptación y `estado: asignado` pasan a escribirse solo desde el servidor, y `conductor.foto` = foto aprobada. Tareas 001-T4 y 001-T8.
4. **Formato de `usuarios`:** sin campos nuevos; las reglas impiden crear con campos de membresía o `deshabilitado`; la app deja de escribir `comprobanteUrl/At`. Tareas 001-T3 y 001-T10.
5. **Datos nuevos en producción:** `config/comision`, `conductores_estado` (+ `movimientos`, `decisiones`), `recargas`, `validaciones/` y `fotos_aprobadas/`.
6. **Borrado de presencias por el servidor:** una vez al entrar en vigor (D-9) y cada vez que alguien pierde el nivel de recibir (RF-65). Tareas 001-T5.
7. **Eliminar archivos:** lista de la sección 7, más el export `expirarMembresiasVencidas`. Tarea 001-T10 (y 001-T6 para el export).
8. **`Info.plist`:** nuevo texto de `NSCameraUsageDescription` ("Usamos la cámara para tu foto de perfil y para validar tu identidad como conductor"). Android no necesita permiso: `image_picker` abre la cámara del sistema. Tarea 002-T5.
9. **Versión mínima en Remote Config** (`minimum_required_version`): la sube el usuario en el paso 3c; obliga a actualizar también a los clientes.
10. **Dependencias:** ninguna nueva (Dart ni npm). Solo un script nuevo en `functions/package.json`.
11. **Canales de notificación:** ninguno nuevo.
12. **Endpoints HTTP públicos nuevos** (`wompiEventos`, `wompiRegreso`), protegidos por la firma de Wompi y por la consulta con llave privada.
13. **Cambio de arquitectura de la aceptación** (D-1): aceptar pasa a depender de una función invocable.
14. **Desviaciones de lo pedido:** llave pública de Wompi en el servidor (D-8), y pasar Wompi a producción antes del paso 3a (sección 11).
15. **`AGENTS.md` y `MEMORY.md`:** actualizar el árbol y el estado al final (002-T8).

## 9. Orden global de las tareas
001-T1 → 001-T2 → 002-T1 → 001-T3 → 002-T2 → 001-T4 → 001-T5 → 001-T6 → 002-T3 → 001-T7 → 002-T4 → 001-T9 → 001-T8 → 002-T5 → 002-T6 → 002-T7 → 001-T10 → 002-T8.
Primero la lógica pura y las reglas con sus pruebas, después el servidor, después los datos de la app y al final las pantallas y la limpieza. Ninguna tarea publica, hace commit ni escribe datos de producción.

## 10. Pruebas
- **Dart** (`flutter test`, espejo de `lib/` en `test/`, falsos en `testing/fakes/`): `DriverStatus` (niveles, saldo exigido, primera carrera, aviso bajo), lectura de services con `fake_cloud_firestore`, ViewModels con repositorios falsos (aceptar: saldo insuficiente → diálogo de RF-19 con el monto; valor cambiado → valor nuevo; primera carrera → aviso RF-58; al completarla → RF-59) y pantallas (texto exacto de RF-19, desglose de CA-16, lista compacta de CA-44, aviso de no retirable, alerta de identidad, sin galería). `test/arquitectura_capas_test.dart` en verde.
- **Functions** (`cd functions && npm test`): CA-2 ($600, $655, $656), CA-3, CA-4 (sube y baja), CA-5 y CA-17 (idempotencia por id), CA-13, CA-14, CA-16 (3.000 / 6.100 / 11.200 / 16.400 / 21.600, y 50.000 rechazada), CA-18 a CA-20 (pendiente, rechazada, tarde, vencida), CA-38, CA-39, RF-68, transiciones de identidad (002 CA-10, CA-11, CA-14, CA-17) y firma de eventos válida e inválida. `npm run test:emulador` (necesita el emulador): dos aceptaciones simultáneas dejan una asignada (CA-34).
- **Reglas** (`cd rules-tests && npm test`, emulador con Java 21): CA-1, CA-10, CA-11 (rechazos directos de la app tras la entrada en vigor), CA-21, CA-22, CA-23, CA-24 (tabla de transiciones), CA-40 (nadie escribe fechas ni la marca del servidor), CA-42; 002 CA-3, CA-4, CA-13, CA-15; y antes de la entrada en vigor, que todo siga como hoy. La tabla de `condicion_conductor.CASOS` se recorre contra las reglas.
- **Manual con dos teléfonos** (cuentas de prueba del grupo de D-7 y Wompi en pruebas): CA-30 de la 001 (aprobación, primera carrera con su mensaje, aviso de recargar, recarga con desglose, segunda carrera con comisión, bajar del mínimo y seguir apareciendo, mensaje al aceptar, recargar y aceptar) y CA-21 de la 002 (fotos, rechazo, bloqueo, desbloqueo, cambio de foto) en Android e iPhone; pago rechazado, abandonado y aprobado con la app cerrada; cada pantalla en teléfono pequeño, grande y tablet, claro y oscuro (CA-29; 002 CA-20).

## 11. Pasos manuales del usuario (en orden)
1. **Antes de construir 001-T6 y 001-T9:** confirmar por escrito la regla de Apple y de Google sobre recargar este saldo con una pasarela externa (CA-32). Puede cambiar el diseño.
2. Wompi en pruebas: en el panel, copiar las llaves `pub_test_`, `prv_test_` y los secretos de integridad y de eventos de pruebas. Cargarlos con `firebase functions:secrets:set WOMPI_PUBLIC_KEY` (y `WOMPI_PRIVATE_KEY`, `WOMPI_INTEGRITY_SECRET`, `WOMPI_EVENTS_SECRET`). Nunca en git ni en el chat.
3. En la consola de Firestore, crear `config/comision` con `porcentajeWompi: 0.0265`, `cargoFijoWompi: 700`, `iva: 0.19`, `bonosActivos: false` y `pruebas: { <uid conductor de prueba>: <fecha>, <uid cliente de prueba>: <fecha>, <uid de la cuenta de revisión de Apple>: <fecha> }`. **Sin `entradaEnVigor`.**
4. Publicar reglas e índices: `firebase deploy --only firestore:rules,firestore:indexes,storage` (con las pruebas de reglas en verde).
5. Publicar funciones: `firebase deploy --only functions` (confirmar el borrado de `expirarMembresiasVencidas`).
6. En el panel de Wompi (pruebas), poner como URL de eventos la de `wompiEventos`.
7. Prueba manual de la sección 10 con las cuentas del grupo de prueba.
8. Política de privacidad (capturas, cuenta de pago, datos que se conservan) y declaraciones de datos en las tiendas; revisión del abogado (002 CA-23).
9. Compilar con `make build-android` / `make build-ios`, enviar a las dos tiendas con lanzamiento manual; para Apple, cuenta de revisión del grupo de prueba y nota con la tarjeta de pruebas de Wompi.
10. Aprobada la versión: pasar Wompi a producción (secretos de producción, URL de eventos en el panel de producción y `firebase deploy --only functions` para tomar los secretos nuevos) y hacer una recarga real de $10.000 con una cuenta del grupo de prueba. **Recomendado antes del paso 11:** si no, desde la entrada en vigor nadie podría recargar de verdad.
11. Entrada en vigor, a una hora de poca demanda y con administradores revisando: (a) botón "Activar comisión" del panel del administrador; (b) liberar la versión en las dos tiendas; (c) cuando ya se descargue en las dos, subir `minimum_required_version` en Remote Config.
12. Después de que Apple apruebe con la recarga: encender los bonos (`bonosActivos`), que no están en esta versión.
13. Para la 003, más adelante: política de regiones de SMS de Firebase Auth (solo Colombia) y su costo.

## 12. Riesgos y orden de publicación (RF-64)
- **Orden:** reglas e índices → funciones → app en tiendas retenida → Wompi a producción → entrada en vigor → liberar → versión mínima. Las reglas y funciones nuevas no cambian nada sin `entradaEnVigor` (salvo el grupo de prueba y el cierre del hueco de `usuarios`). Si algo falla antes del paso 11a, se puede volver a las reglas y funciones anteriores; después no, porque `entradaEnVigor` no se borra desde la app.
- **Aceptar más lento:** la función invocable puede tardar 1-3 s en arranque en frío. Si molesta, `minInstances: 1` en `aceptarSolicitud` (cuesta).
- **Copias con segundos de retraso** (`deshabilitado`, pausa): un conductor recién pausado o deshabilitado puede leer o publicar unos segundos más.
- **Versiones viejas:** no pueden quedar asignadas desde la entrada en vigor y muestran un error genérico; clientes viejos ven conductores sin validar hasta 30 min (aceptado).
- **Wompi:** lo de la sección 5 sin comprobar; secretos fijados al publicar (cambiarlos exige volver a publicar funciones, no la app).
- **Tiendas:** la regla de pagos externos (paso 1) sigue sin comprobar.
- **Día del cambio:** nadie trabaja hasta que lo aprueben; revisión a mano.
- **Prueba de concurrencia fuera de la CI:** `test:emulador` se corre a mano.
- **Límite de lecturas en reglas:** las reglas nuevas leen como máximo `usuarios`, `conductores_estado`, `sanciones_conductores` (antes de la entrada en vigor) y `config/comision`; no comprobé el límite en la documentación de Firebase.

## 13. Cambio 2026-12-22: recargas de $2.000 a $20.000 en lista compacta
Spec: RF-24 y RF-61 reescritos, RF-69 nuevo, CA-16 reescrito, CA-44 nuevo. Bono: el de $1.000 en
$20.000 se mantiene apagado (`bonosActivos` se sigue ignorando). Sin reglas, sin datos nuevos, sin
dependencias, sin formato nuevo de `solicitudes` ni `usuarios`, sin archivos que se borren o creen.

**Decisión D-13 — elegida al abrir: $10.000** (la que tenga `balance == 10000`; si el servidor no
la devuelve, la primera). Es la recarga del medio, la misma que se elegía hasta hoy (los tests ya
esperan "Pagar $11.200") y no deja preelegida la de $2.000, la de peor proporción de costo (un
tercio). Descartada: la primera de la lista ($2.000), que es lo que hace el código hoy con
`value.first`. Constante en el ViewModel, no en el servidor (no hace falta configurarla).

**Lista compacta (RF-69).** `_QuoteOption` pasa a una fila de alto mínimo 44 y radio 12 con el
texto "$10.000 · pagas $11.200" (una línea; con letra grande se parte en dos sin cortar); la
elegida con los colores del botón principal (`controlColors`, ya los usa), sin el desglose en la
fila. Debajo de la lista, una sola línea "Saldo $X + costo de transacción $Y = $Z" de la elegida,
pegada al aviso de no retirable y al botón "Pagar $Z". Se reutiliza todo lo de la pantalla; sin
widgets nuevos fuera de ella.

### Archivos (solo se MODIFICAN)
Servidor:
- `functions/wompi.js`: `RECARGAS = [2000, 5000, 10000, 15000, 20000]`; comentario de `cotizar`
  (l. 132, "las tres recargas" → "las cinco"). Mensaje de `nuevaRecarga` con una recarga que no
  está: hoy "Recarga no disponible."; propuesto "Esa recarga ya no está disponible. Elige otra."
  (pregunta 1).
- `functions/index.js`: solo los comentarios de `cotizarRecargas` y `crearRecarga` ("tres").
- `functions/wompi.test.js`: lista de 5; montos 3.000 / 6.100 / 11.200 / 16.400 / 21.600; cotización
  de 5 filas; "lo que queda tras Wompi cubre el saldo" recorre las 5; test nuevo: `nuevaRecarga` con
  `50000` lanza `invalid-argument` (y el test de valores inválidos deja de usar `15000`, que ahora es
  válida: usar `25000`).

App:
- `testing/fakes/fake_wallet_repository.dart`: las 5 cotizaciones.
- `test/data/services/wallet/wallet_service_test.dart`: cotización de 5 (sin 50.000 / 52.500); el
  caso de la l. 163 (`saldo: 50000` de una recarga leída) puede quedar: es lectura de datos, no
  oferta; se cambia a 20.000 para no confundir.
- `lib/data/services/wallet/wallet_service.dart`: solo el comentario de `createRecharge` ("tres").
- `lib/ui/driver_wallet/view_models/driver_wallet_view_model.dart`: D-13 y el comentario de
  `loadQuotes`.
- `lib/ui/driver_wallet/widgets/driver_wallet_screen.dart`: lista compacta y desglose junto a Pagar.
- `test/ui/driver_wallet/view_models/driver_wallet_view_model_test.dart`: al abrir queda $10.000;
  sin $10.000 en la cotización queda la primera; elegir $5.000 → `selected.amountToPay` 6.100.
- `test/ui/driver_wallet/widgets/driver_wallet_screen_test.dart`: en `screenVariants` (ya incluye
  320×568 con letra 1,6, claro, oscuro y tablet) las 5 filas "$X · pagas $Z" sin excepción de
  overflow; una sola línea de desglose (la de $10.000); en 390×844 las 5 filas visibles sin
  desplazar; tocar "$5.000 · pagas $6.100" cambia el desglose a "Saldo $5.000 + costo de
  transacción $1.100 = $6.100" y el botón a "Pagar $6.100"; ningún texto con $50.000.

### Orden de publicación (comprobado en el código)
- La app de las tiendas (1.0.12+77) no llama a `cotizarRecargas` ni a `crearRecarga`: el cambio no
  la toca.
- La app de `dev` actual pinta **cualquier número** de filas: `_recharges` recorre `for (final q in
  quotes)` y `wallet_service.quote()` lee la lista entera sin tamaño fijo. Con la función nueva y la
  app de `dev` sin actualizar: se ven 5 tarjetas grandes con su desglose (más scroll) y queda elegida
  la de $2.000 (`value.first`). Funciona; solo se ve peor.
- Al revés (app nueva con la función vieja) también funciona: 3 filas, elegida $10.000, y la de
  $50.000 se sigue aceptando.
- **Orden: funciones primero, después la app.** No hay dependencia dura en ningún sentido; con las
  funciones primero ninguna app puede pedir ya los $50.000. Si las funciones de la 001 todavía no
  se han publicado (paso 5 de la sección 11), esto va dentro de esa misma publicación y no cambia
  nada del orden de la sección 12.

### Compatibilidad
Una app que todavía pide $50.000 (una compilación de `dev` anterior a este cambio) recibe de
`crearRecarga` un `HttpsError('invalid-argument', <mensaje de nuevaRecarga>)` y no se crea
`recargas/{ref}` ni el pago (RF-47). `invokeFunction` (`wallet_service.dart`) pasa el mensaje tal
cual para `invalid-argument`, y la pantalla lo muestra en "No se pudo iniciar la recarga". Las
recargas de $50.000 ya creadas (pendientes o acreditadas) se siguen leyendo y acreditando: ni
`resolverTransaccion` ni la lectura de `recargas` miran `RECARGAS`.

### Pruebas y verificación
`cd functions && npm test` · `flutter analyze` · `flutter test` · `cd rules-tests && npm test`
(sin cambios, debe seguir en verde) · `npm run test:emulador` (a mano, sin cambios). Manual: "Mi
saldo" en teléfono pequeño con letra grande y en oscuro (CA-44).

## 14. Cambio 2026-12-22: validación previa, aceptar exige validación, Terminar membresías y aviso de actualización
Specs aprobadas el 2026-12-22. 001: RF-41, RF-46, RF-57, RF-64, RF-65, RF-70 a RF-77, CA-45 a CA-55.
002: RF-6, RF-18, RF-25, RF-26, RF-44, RF-46 a RF-48, CA-25 a CA-33. Las secciones 1 a 13 siguen
valiendo salvo lo que esta sección marca como superado. La sección 11 (pasos 9 a 11) y el orden de
la sección 12 quedan reemplazados por el "Orden de publicación" de la spec 001 (resumido en 14.8).

Estado de partida (código de `dev`, commit `d7ed2c3a`): fuera del modo nuevo, `asignacion.js` sigue
exigiendo la membresía (`revisarMembresia`) y no mira la identidad, el valor visto ni la carrera
activa; `enviarContraoferta` no revisa nada; la app solo muestra la alerta de identidad y "Mi saldo"
según `commissionMode` y publica la presencia con la membresía (`_online`, `_checkMembership`); la
app lee `config/comision.pruebas` (`CommissionProgram.testers`); `activarEntradaEnVigor` borra
todas las presencias anteriores al instante; las funciones de membresía se apagan con `modoNuevo`
(entrada en vigor o grupo de prueba); no existe `finMembresia`.

### 14.1 Decisiones nuevas (y la alternativa descartada)
| # | Decisión | Descartada y por qué |
|---|---|---|
| D-7b (reemplaza D-7 en las reglas) | **La rama vieja de las reglas depende del fin de la membresía.** `membresiaTerminada(c)` = `c.finMembresia` es timestamp `<= request.time`, o `vigente(c)`. Antes: exactamente lo de hoy (membresía y pausa en `esNuevaAsignacion`). Desde ahí, en toda escritura que ponga o cambie `conductor.id` o pase a `asignado`: la solicitud estaba abierta, pasa a `asignado` y el conductor `puedeRecibir` (`conductores_estado`: validada, sin `deshabilitado`, sin `pausadoHasta` vigente); si escribe el conductor, se asigna a sí mismo con `aceptaParaSiMismo` (no toca el valor); si escribe el dueño, la contraoferta de ese conductor sigue en `resource.data.contraofertas` en `pendiente_cliente` y el valor que queda es el de la oferta. Escribir su propia contraoferta (agregarla o cambiarla) exige `puedeRecibir(request.auth.uid)`. El grupo de prueba sigue sin contar en las reglas. | Que la rama vieja mire `usuarios.deshabilitado` y `sanciones_conductores`: 3 lecturas más y se pasa del límite de 10 (14.3). No hace falta: ver D-17. |
| D-9b (reemplaza D-9) | **`activarEntradaEnVigor` quita solo las presencias de quien no cumple el nivel de recibir** (RF-65): lee `conductores_conectados`, lee en lotes los `conductores_estado` de esos uid y borra la presencia si `!puedeRecibir(estado, ahora)` (sin documento = sin validar). No escribe `finMembresia`: la entrada en vigor cuenta como fin de la membresía en reglas y funciones (Definiciones de la spec). Repetirla repite solo esta revisión. `presenciaAnterior` se reemplaza por `presenciasAQuitar(presencias, estados, ahora)` en `comisiones.js`. | Borrar todas y que los validados vuelvan a publicar: los saca del mapa del cliente hasta su siguiente posición, y la spec pide conservarlos sin reconectarse. |
| D-10b (reemplaza D-10) | **Las funciones de membresía se apagan con el fin de la membresía** (`membresiaTerminada(config, ahora)` en `condicion_conductor.js`, la misma definición que en las reglas): `tareasCada30Min` deja de vencer membresías; `onMembresiaActivada` y `recordarMembresias` dejan de actuar (también para el grupo de prueba desde su fecha, como hoy); el aviso "Comprobante recibido" a los administradores sigue hasta el fin de la membresía (P4). | Apagarlas con la versión nueva: las versiones viejas aún aceptan con la membresía en el periodo 3 y la necesitan vencida a tiempo. |
| D-14 | **Fase previa en las funciones:** fuera del modo nuevo, `aceptar`, `contraofertar` y `aceptarOferta` ya no miran la membresía. Exigen `puedeRecibir(estado)` y además, por si falta la copia, `usuarios.deshabilitado != true` y `sanciones_conductores.bloqueadoHasta` vencido (ya se leen; `contraofertar` añade la sanción a su `getAll`); valor visto (`revisarValor`, RF-55, al aceptar); solicitud abierta; sin otra carrera activa (`leerConductor`, RF-56). Sin saldo ni comisión: `puedeAceptar(..., { previa: true })` salta solo el saldo. `revisarMembresia` y `MENSAJES.membresia` quedan sin uso y se borran. | Mantener la membresía en las funciones hasta el fin de la membresía: la versión nueva ya no la muestra ni la activa, y la spec (RF-41) dice que en la versión nueva deja de contar desde que se usa. |
| D-15 | **Motivo `identidad`:** cuando falla porque `identidad != 'validada'` (sin documento = `sin_validar`), el rechazo es `failed-precondition` con `details: { motivo: 'identidad', identidad: <estado del servidor> }` y el mensaje "Valida tu identidad para aceptar solicitudes". Deshabilitado y pausa siguen como `no_habilitado`. Vale en las dos fases. `aceptarOferta` (cliente) lo sigue convirtiendo en `no_disponible`. En `condicion_conductor.CASOS` los casos de identidad pasan a motivo `identidad`. | Un solo `no_habilitado` con el texto del servidor: la app no sabría qué diálogo de RF-48 mostrar. |
| D-16 | **En la fase previa la asignación también escribe `carreraActiva`**, con `previa: true` y `primera: false`. Es el candado que evita dos aceptaciones a la vez del mismo conductor (CA-34 en la fase previa) sin consultas fuera de la transacción. Al terminar la carrera, `liquidar` la suelta sin cobrar (`calcularCobro` devuelve `null` sin `desde` o con `asignadaEn < desde`, RF-44). `puedeAceptar` y `revisarConductor` no restan comisión ni gastan la primera por una pendiente `previa`; `cobroVencido` no la manda a revisión. | No escribir nada en la fase previa: dos aceptaciones simultáneas de dos solicitudes podrían terminar las dos (la consulta de activas de una transacción no ve la otra). |
| D-17 | **`deshabilitado` y la pausa en `conductores_estado` (comprobado):** se copian al aprobar la identidad (`identidad.decidir`, `functions/identidad.js:69-94`, desde `usuarios` y `sanciones_conductores`) y en cada cambio (`onUsuarioConductorCambiado`, `onSancionCambiada`). Quien no tiene la copia nunca fue aprobado, así que no cumple el nivel de recibir: las reglas pueden leer solo `conductores_estado`. Hueco conocido: la copia tarda segundos (riesgo ya aceptado, sección 12). El reparto (`repartirSolicitud`) sí deja fuera a `usuarios.deshabilitado == true` en la fase previa, sin lecturas extra (ya tiene el perfil). | Copiar `deshabilitado` a todos los conductores al publicar: escritura masiva en producción (RF-41 la excluye). |
| D-18 | **RF-70 sin leer `pruebas`:** nuevo disparador `onConfigComisionEscrita` (`config/comision`) que copia la fecha de cada uid de `pruebas` a `conductores_estado/{uid}.pruebaDesde` (y la borra al quitarlo). La app decide la fase con `config/comision.entradaEnVigor` y su propio `pruebaDesde` (`CommissionProgram.activeFor(status, now)`), y programa un `Timer` hasta la fecha que falte para cambiar sin reiniciar (CA-46, CA-55). `watchProgram` deja de leer `pruebas` y lee `finMembresia`. **Paso manual:** el disparador solo corre desde la publicación, así que `pruebas` se guarda (o se vuelve a guardar) en la consola después del paso 1. | Una función invocable "¿desde cuándo rige para mí?": no avisa si cambia con la app abierta y añade una llamada en cada inicio. |
| D-19 | **`terminarMembresias`**: invocable de administrador (`exigirAdmin`). En una transacción: con `entradaEnVigor` → `{ yaTerminada: true, porComision: true }` sin escribir; con `finMembresia` → `{ yaTerminada: true, finMembresia }`; si no, escribe `finMembresia: serverTimestamp()`. Devuelve el instante en ms. Igual que `activarEntradaEnVigor`. | Escribir `finMembresia` desde la app del administrador: las reglas de `config` niegan toda escritura de la app (RF-34). |
| D-20 | **Textos por fase en la app:** cada ViewModel que muestra un texto de RF-47 o RF-48 recibe la fase de `DriverStatusRepository` (`watch` + `watchProgram`) y elige la tabla. Registro de conductor y preguntas frecuentes usan un único texto, el de la fase previa ("Después valida tu identidad: cuando un administrador la apruebe, podrás aceptar viajes."), que también es cierto después. | Un texto fijo en todas partes: RF-47 pide los textos de hoy desde la entrada en vigor. |
| D-21 | **Pantalla de actualización (RF-74):** la obligatoria es una ruta de pantalla completa que no se cierra (`PopScope(canPop: false)`, sin `pop` al tocar "Actualizar": abre la tienda y se queda). La usan el splash y `AppUpdateGate`; el gate no la vuelve a abrir si ya está puesta y, mientras haya una obligatoria, no aplica la espera de 30 min de `AppUpdateViewModel`. La opcional sigue siendo `showDialog` con la tarjeta nueva. Títulos y textos por defecto en `AppUpdate` (`title`, `message`, con `trim`). | Seguir con el diálogo de hoy para la obligatoria: hoy, al tocar "Actualizar" en el aviso al volver, el diálogo se cierra y la app queda usable detrás (incumple RF-74). |
| D-22 | **Color crema con nombre:** `AppColores.cream = Color(0xFFFFF4E6)` y, en `AppPalette`, `brandBackground` (crema en claro, `#121417` en oscuro). Solo los usa la pantalla de actualización. | Color suelto en la pantalla (lo prohíbe la regla 4 de pantallas). Nota: `core/app_colores.dart` y `core/theme/` son legacy; la spec pide expresamente el color en la paleta. |
| D-23 (**para el usuario**, 14.9 pregunta 1) | **Claves `update_title` y `update_message`:** recomendado (A) añadirlas a `core/services/app_remote_config_service.dart` con el mismo patrón que `minimum_required_version` (constante, valor por defecto `''`, `fetchUpdateTitle()`/`fetchUpdateMessage()`) e inyectarlas en `AppUpdateService.production` como los otros dos `fetcher`. Es lo mínimo y conserva el único `fetchAndActivate` compartido (el que evita el `cancelled` de iOS). Va contra "no se agrega nada en legacy" de AGENTS.md. | (B) Mover `AppRemoteConfigService` a `data/services/remote_config/remote_config_service.dart`: además arrastra `core/widgets/conectividad_gate.dart`, que llama a `invalidateStaticMapsKeyCache()` y no puede importar `data/` (`core/` no importa capas superiores, lo verifica `test/arquitectura_capas_test.dart`); sería una migración aparte con su propia auditoría. (C) Que `AppUpdateService` lea Remote Config por su cuenta: un segundo `fetchAndActivate` que vuelve a traer el `cancelled` de iOS. |
| D-24 (**para el usuario**, 14.9 pregunta 2) | **Hallazgo: `config/comision` lo lee cualquiera con sesión, también `pruebas`** (uid de prueba y de la cuenta de revisión de Apple). Un uid por sí solo no abre nada (`usuarios` y `conductores_estado` solo los lee su dueño o un administrador), pero deja ver qué cuentas son de prueba y desde cuándo. Recomendado (A) dejarlo así en esta salida: con D-18 la app ya no lee `pruebas`, y moverlo después es solo servidor y reglas. (B) Moverlo a `config/comision_pruebas`, que solo lee un administrador: cambia `firestore.rules` (un `match /config/comision_pruebas` con `isAdminRole()` antes del `match /config/{id}` general… en Firestore no hay prioridad entre `match`, así que el general se cambia a `id != 'comision_pruebas'`), `leerConfigComision` (lee los dos documentos), el disparador de D-18 y el paso manual 3 de la sección 11. | — |

### 14.2 Servidor (`functions/`)
- **`condicion_conductor.js`:** `membresiaTerminada(config, ahora)`; `puedeAceptar(estado, valor, ahora, { estadoCarreraActiva, gratis, previa })` (con `previa` no exige saldo; una pendiente con `carreraActiva.previa` no resta ni gasta la primera); motivo `identidad` cuando `identidad != 'validada'` (D-15); `CASOS` con el motivo nuevo y una columna `previa` (acepta en la fase previa: validado sin saldo sí; sin validar, en revisión, rechazado, bloqueado, deshabilitado, en pausa y con otra carrera activa no).
- **`asignacion.js`:** D-14, D-15 y D-16 en las tres funciones; `rechazo('identidad', { identidad })`; `contraofertar` lee también `sanciones_conductores/{uid}`; se borran `revisarMembresia` y `MENSAJES.membresia`. La foto sigue la de hoy en la fase previa (`fotoDePerfil`, 002 RF-27) y la aprobada en modo nuevo.
- **`comisiones.js`:** `presenciasAQuitar` (D-9b) en lugar de `presenciaAnterior`; `cobroVencido` ignora `previa`.
- **`membresias.js`:** `siguenMembresias`, `avisaMembresiaActivada`, `avisoActivacionConductor` (rama del comprobante) y `recordatorioPara` con `membresiaTerminada` (D-10b; los dos últimos además con `modoNuevo` para el grupo de prueba, como hoy).
- **`identidad.js`:** `aviso('identidad_aprobada', { previa })`: en la fase previa "Un administrador aprobó tus fotos. Ya puedes aceptar solicitudes."; si no, el de hoy. `identidadDecidir` pasa `previa = !modoNuevo(config, conductorId, ahora)` (lee `config/comision`).
- **`index.js`:** `terminarMembresias` (D-19); `activarEntradaEnVigor` con D-9b; `onConfigComisionEscrita` (D-18); `crearRecarga` rechaza fuera del modo nuevo con `failed-precondition`, `motivo: 'fase_previa'` y "Las recargas todavía no están disponibles." antes de crear nada (RF-54, CA-46); `repartirSolicitud` deja fuera a `deshabilitado == true` (D-17); `tareasCada30Min`, `onMembresiaActivada`, `recordarMembresias` y `onSolicitudActivacionConductor` pasan `config` a las funciones de `membresias.js` ya cambiadas; comentarios de la asignación (líneas 3058-3065) sin `membresia`.

### 14.3 Reglas (`firestore.rules`) — permiso ya dado en la spec (001 "Requiere permiso", punto 1; 002 punto 1)
- `comision()`: `exists(config/comision) ? get(...).data : {}` (2 llamadas), leído **una sola vez** por evaluación y pasado como parámetro (`vigente(c)`, `membresiaTerminada(c)`, `conductorAjenoPuedeEscribir(c)`). Hoy `vigente()` se evalúa hasta dos veces en un `update` y cada una hace 3 llamadas.
- Rama vieja (sin `vigente(c)`): `!membresiaTerminada(c)` → exactamente lo de hoy; si no, D-7b (`asignacionTrasMembresia(c)` y `ofertaTrasMembresia()`).
- Antes de escribir, la tarea confirma con `git log -p` de `trip_request_firestore_service.dart` y de sus antecesores (versiones 1.0.7 a 1.0.12, mismos commits que 001-T3) qué claves escribe el cliente viejo al aceptar una contraoferta (`contraofertas.{uid}` o solo el `contraoferta` legacy; `tarifa.total` o `valorServicioPropuesto`) y lo anota aquí. Si alguna versión publicada usa solo `contraoferta`, la oferta vigente se busca también ahí.
  **Confirmado (001-T15, 2026-12-22)** en 1.0.7+53 (`42b8ff26`), 1.0.8 (`6818cb99`), 1.0.11+75 (`6dc73fef`) y 1.0.12+77 (`21614949`): `aceptarContraofertaDeConductor` lee la oferta de `contraofertas.{uid}` (`pendiente_cliente` con `valor`) y escribe con `set` merge `estado: 'asignado'`, `conductor` (el de la oferta), `valorServicioPropuesto`, `tarifa.{total,propuestaCliente}` (los dos con el valor de la oferta), `contraoferta` (`aceptada_cliente`), `estadoContraoferta`, `fechaAceptacionContraoferta` y borra `contraofertas`. Además todas tienen `aceptarContraoferta` (legacy), que solo se usa si no hay mapa y lee la oferta del campo `contraoferta` (con `conductor`): las reglas buscan la oferta también ahí. El conductor viejo contraoferta escribiendo `contraoferta` y `contraofertas.{uid}` a la vez y nunca retira la suya. Las reglas comparan `tarifa.total` y `valorServicioPropuesto` con el valor de la oferta.
  **Ajuste (2026-12-22, decisión 4 de 001-T15):** desde el fin de la membresía el dueño no agrega ni cambia contraofertas (`duenoSinInventarOfertas`): solo borra entradas de `contraofertas.{id}` y, en la `contraoferta` legacy, no agrega ni cambia `conductor`, no pone `valor` distinto de `null` y no la vuelve a `pendiente_cliente`. Revisado en los mismos commits (y en 1.0.13): el cliente solo escribe al rechazar `contraofertas.{id}` borrado + `contraoferta.estado: 'rechazada_cliente'`, o (`rechazarContraoferta` legacy) `contraoferta: {estado: 'rechazada_cliente', respondedAt, updatedAt}` con `set` merge; al cambiar la oferta, `contraoferta: {estado: 'sin_contraoferta', valor: null, updatedAt}` y borra `contraofertas`; al aceptar, la escritura de asignación de arriba (no cambia). Ninguna versión escribe un valor propio en una contraoferta. Antes del fin, como hoy. Sin lecturas nuevas.
- `finMembresia` no lo escribe ninguna app: ya lo cubre `match /config/{id}` (`allow write: if false`); solo se añade la prueba.
- **Conteo de `get()`/`exists()` del peor caso, sin contar con la caché** (límite 10 por escritura de un documento; la documentación dice que algunas llamadas repetidas "pueden" ir a la caché, sin garantizarlo):

  | Escritura (desde el fin de la membresía) | Llamadas |
  |---|---|
  | Conductor con la versión vieja que se asigna | `comision()` 2 + `isConductorRole()` 2 + `puedeRecibir(propio)` 2 = 6 |
  | Conductor con la versión vieja que contraoferta | 2 + 2 + 2 = 6 |
  | Cliente con la versión vieja que acepta una contraoferta | `comision()` 2 + `puedeRecibir(conductor de la oferta)` 2 = 4 |
  | Antes del fin (rama de hoy), conductor que se asigna | 2 + 2 + `membresiaVigente` 1 + `sinPausaPorCancelaciones` 3 = 8 |
  | Lectura de una abierta | 2 + 2 (rol o `puedeRecibir`) + `isAdminRole()` 1 = 5 |

  Con `comision()` evaluado dos veces se llegaría a 10 en la rama de hoy: por eso se pasa como parámetro. La prueba de reglas del peor caso de cada fila debe pasar (permitido) en el emulador.
- `rules-tests`: `helpers.js` siembra `config/comision` con y sin `finMembresia`; nuevas pruebas en `comision_identidad.test.js` (CA-47 y 002 CA-29, CA-31, CA-33): sin `finMembresia` todo como hoy (con membresía sí, sin ella no, también a un validado); con `finMembresia`, o solo con `entradaEnVigor`, asignarse y contraofertar se rechazan sin validar, deshabilitado o en pausa (con o sin membresía) y se permiten a un validado sin membresía; cliente viejo con oferta retirada, valor distinto o conductor no validado se rechaza; un cliente no pone un conductor sin validar pasando a `en ruta`; un conductor sin validar con una carrera ya asignada la lleva hasta `completado` y la cancela; nadie escribe `finMembresia`; los casos de `CASOS` (columna `recibir`) contra la rama vieja.

### 14.4 App (Flutter)
- **Datos:** `CommissionProgram` sin `testers`, con `membershipEndedAt` (`finMembresia`) y `membershipOver` (fin o entrada en vigor); `DriverStatus.testerSince` (`pruebaDesde`); `activeFor(DriverStatus status, DateTime now)` y `nextChange(status, now)` para el `Timer`. `IdentityRequiredException(IdentityState? state)` en `driver_request_exceptions.dart`; `assignmentError` traduce `motivo: 'identidad'` (lee `details.identidad` con el mismo `switch` de `DriverStatusFirestoreService.parse`, que se extrae a una función) y `fase_previa`. `DriverStatusRepository.terminateMemberships()` → `terminarMembresias`. Falsos y pruebas.
- **Inicio del conductor (`driver_home`):** `_online = isConnected && (commissionMode ? canReceive : !disabled && sin pausa)`, con `_status`; se borran `hasMembership`, `_wasActive`, `_checkMembership`, `_confirmExpired` y `_membershipTimer`. `identityAlert` también en la fase previa (sin `commissionMode`). Antes de "Aceptar" y antes de abrir la hoja de "Contraofertar", si el estado ya llegó y no está validado, sale el diálogo de RF-48 de su estado y fase (`showIdentityRequired` en `driver_home_dialogs.dart`); si no llegó, se llama al servidor. Si el servidor responde `IdentityRequiredException`, el mismo diálogo (con estado) o el genérico (sin estado); en la contraoferta, la hoja se cierra como con el saldo. "Validar identidad", "Corregir" y "Ver estado" → `RutasApp.validarIdentidad`; "Escribir a soporte" → `RutasApp.soporteChat`. `Timer` hasta `nextChange` (CA-55).
- **Membresía muerta en la app:** `DriverProfile.membershipActive`, `membershipExpiresAt`, `hasMembershipAt` y su lectura en `user_firestore_service.dart:404-423`; las pruebas que los usan.
- **Textos por fase (D-20):** `identity_status_banner.dart` (alerta del inicio), `identity_validation_screen.dart` (autorización, "No autorizo", retirar, en revisión, validada) y su ViewModel, `edit_profile_screen.dart` (aviso de cambio de foto) y su ViewModel, `admin_identity_review_screen.dart` ("Ya puede aceptar solicitudes." / el de hoy) y su ViewModel; `driver_registration_screen.dart:138` y `faqs.dart:35` con el texto único. Ninguno menciona membresía, comisión, saldo ni pagos (prueba con la lista `_forbidden` que ya usan las pantallas).
- **"Mi saldo" oculto en la fase previa (RF-70):** `AccountViewModel` recibe la fase (`watchProgram` + su `DriverStatus`) y `account_screen.dart` no pinta la tarjeta "Mi saldo" ni su aviso fuera del modo comisión; el inicio ya lo condiciona con `commissionMode`. El aviso de saldo al eliminar la cuenta (RF-38) sigue mostrándose solo con saldo > 0.
- **Administrador (`admin_settings`):** fila y doble confirmación de "Terminar membresías" con los textos de RF-72 (principal "Continuar"; peligro solo en el botón final, `dangerButtonStyle`); después, "Desde el {fecha}, {hora}" o "Terminaron al activar la comisión"; no aparece con entrada en vigor. "Activar comisión" añade la frase de RF-64 si aún no hay fin de la membresía. `AdminSettingsViewModel.terminate` (`Command0`). `admin_driver_view_model.dart` pasa a `activeFor(status, now)`.
- **Actualización (diseño C):** `ui/app_update/widgets/mandatory_update_screen.dart` (pantalla completa, D-21) y `update_available_dialog.dart` (tarjeta opcional con la ilustración `assets/img/carro.png` y `moto.png` sobre el halo ámbar); `AppUpdate.title`/`message` con los textos por defecto de RF-76; `AppUpdateService` con dos `fetcher` más (D-23); splash y gate con la ruta nueva; `AnnotatedRegion` con el color del fondo; "Versión {nueva} · Tu versión {instalada}" o solo "Tu versión {instalada}". Comprobar en la tarea que al reabrir ya actualizada vuelve al viaje en curso (lo decide `ResolveStartupUseCase`, sin cambios).

### 14.5 Qué RF cubre cada tarea
| Tarea | RF (001 / 002) |
|---|---|
| 001-T12 condición y asignación en la fase previa | 001 RF-41, RF-55, RF-56, RF-71; 002 RF-3, RF-46, RF-48 (rechazo del servidor) |
| 001-T13 fin de la membresía y funciones de membresía | 001 RF-34, RF-46, RF-57, RF-64, RF-65, RF-72 |
| 001-T14 recargas, aviso, reparto y copia del grupo de prueba | 001 RF-54, RF-70 (servidor); 002 RF-46, RF-47 (aviso push) |
| 001-T15 reglas de la rama vieja | 001 RF-37, RF-71, RF-72; 002 RF-3, RF-4, RF-44, RF-46 |
| 001-T16 datos de la app | 001 RF-70, RF-72; 002 RF-48 |
| 001-T17 inicio del conductor | 001 RF-3, RF-41, RF-71; 002 RF-6, RF-46, RF-48 |
| 001-T18 textos por fase y "Mi saldo" oculto | 001 RF-70; 002 RF-25, RF-26, RF-47 |
| 001-T19 "Terminar membresías" en el panel | 001 RF-64, RF-72 |
| 001-T20 pantalla de actualización | 001 RF-73 a RF-77 |
| 001-T21 cierre | — |

### 14.6 Pruebas
- **Functions** (`cd functions && npm test`, sin emulador): `condicion_conductor.test.js` (membresía terminada por fin o por entrada en vigor; `previa` sin saldo; `identidad` con su estado; `CASOS`), `asignacion.test.js` (fase previa: identidad, deshabilitado del perfil sin copia, pausa de la sanción sin copia, valor cambiado, otra carrera activa, contraoferta del cliente con conductor sin validar → `no_disponible`; nunca `membresia`; `carreraActiva` con `previa`), `comisiones.test.js` (`presenciasAQuitar` con validado, en revisión y sin documento: CA-41; `cobroVencido` con `previa`; liquidar una `previa` no cobra), `membresias.test.js` (D-10b), `identidad.test.js` (texto del aviso por fase), `wompi.test.js` (`fase_previa`). `npm run test:emulador` a mano: dos aceptaciones simultáneas en la fase previa dejan una (CA-34).
- **Reglas** (`cd rules-tests && npm test`): 14.3.
- **Dart** (`flutter test`): ViewModel y pantalla del inicio (diálogo de cada estado en las dos fases, genérico, sin estado conocido no hay diálogo, contraoferta sin abrir la hoja, presencia sin membresía, deshabilitado o en pausa sin presencia); `assignmentError`; `CommissionProgram`/`DriverStatus` (tester con fecha futura cambia con el `Timer`); cuenta sin "Mi saldo" en la fase previa; textos por fase sin palabras prohibidas; panel con las dos confirmaciones; actualización (claves vacías o con espacios → por defecto; sin versión de la tienda → `latest_version`; sin ninguna → "Tu versión X"; atrás no cierra; letra 1,6 y 320×568, tablet, claro y oscuro). `test/arquitectura_capas_test.dart` en verde.
- **Manual:** CA-45 a CA-55 de la 001 y CA-25 a CA-33 de la 002, con dos teléfonos y cuentas de prueba; CA-48 con una compilación local de versión más baja que la mínima o con una mínima de prueba en un proyecto de Remote Config de pruebas, nunca subiendo la mínima en producción.

### 14.7 Archivos
**Se CREAN**
- `lib/ui/app_update/widgets/mandatory_update_screen.dart`
- `test/ui/app_update/{mandatory_update_screen_test,update_available_dialog_test}.dart` (y `test/domain/models/app_update_test.dart` si no existe)

**Se MODIFICAN**
- Servidor: `functions/{condicion_conductor,asignacion,comisiones,membresias,identidad,index}.js` y sus `*.test.js`; `functions/asignacion.emulador.js` (caso de la fase previa).
- Reglas ⚠ (permiso dado): `firestore.rules`, `rules-tests/{helpers,comision_identidad,solicitudes}.test.js` (`helpers.js`).
- App, datos: `lib/domain/models/{driver_status,driver_profile,driver_request_exceptions,app_update}.dart`, `lib/data/services/driver_status/driver_status_firestore_service.dart`, `lib/data/repositories/driver_status/driver_status_repository{,_firebase}.dart`, `lib/data/services/trip_request/driver_request_firestore_service.dart`, `lib/data/services/user/user_firestore_service.dart`, `lib/data/services/app_update/app_update_service.dart`, `lib/config/dependencies.dart`, `testing/fakes/{fake_driver_status,fake_user,fake_trip_request,fake_app_update}_repository.dart`.
- App, legacy (D-22, D-23, **marcado para el usuario**): `lib/core/services/app_remote_config_service.dart`, `lib/core/app_colores.dart`, `lib/core/theme/app_palette.dart`.
- App, pantallas: `lib/ui/driver_home/view_models/driver_home_view_model.dart`, `lib/ui/driver_home/widgets/{driver_home_screen,driver_home_dialogs}.dart`; `lib/ui/identity_validation/view_models/identity_validation_view_model.dart`, `lib/ui/identity_validation/widgets/{identity_validation_screen,identity_status_banner}.dart`; `lib/ui/account/view_models/{account,edit_profile}_view_model.dart`, `lib/ui/account/widgets/{account_screen,edit_profile_screen}.dart`; `lib/ui/admin_identity/view_models/admin_identity_view_model.dart`, `lib/ui/admin_identity/widgets/admin_identity_review_screen.dart`; `lib/ui/admin_settings/view_models/admin_settings_view_model.dart`, `lib/ui/admin_settings/widgets/admin_settings_screen.dart`; `lib/ui/admin_driver/view_models/admin_driver_view_model.dart`; `lib/ui/driver_registration/widgets/driver_registration_screen.dart`; `lib/ui/support/widgets/faqs.dart`; `lib/ui/app_update/view_models/app_update_view_model.dart`, `lib/ui/app_update/widgets/{app_update_gate,update_available_dialog}.dart`; `lib/ui/splash/widgets/splash_screen.dart`.
- Pruebas existentes que cambian: `test/ui/driver_home/**`, `test/data/services/user/driver_user_firestore_service_test.dart`, `test/data/services/membership/membership_firestore_service_test.dart` (usa `hasMembershipAt`), `test/data/services/driver_status/**`, `test/ui/identity_validation/**`, `test/ui/account/**`, `test/ui/admin/**` y `test/ui/admin_identity/**`, `test/ui/splash/**`, `test/data/services/app_update/**`.
- Docs al final: `AGENTS.md` (árbol: `mandatory_update_screen`), `MEMORY.md`, `specs/001-comision-por-carrera/review-notes.md` (solo si algo de la nota deja de ser cierto; hoy ya dice que sin validar no se acepta).

**Se MUEVEN:** ninguno.

**Se ELIMINAN:** ningún archivo. Se borra código muerto dentro de archivos que se modifican: `DriverProfile.membershipActive/membershipExpiresAt/hasMembershipAt` y su lectura; `hasMembership`, `_wasActive`, `_checkMembership`, `_confirmExpired`, `_membershipTimer` del inicio; `CommissionProgram.testers`; `asignacion.revisarMembresia` y `MENSAJES.membresia`; `comisiones.presenciaAnterior`; las pruebas de esos símbolos. `membership_text.dart` se queda (D-12).

### 14.8 Orden de publicación (spec 001, pasos 1 a 8) y qué va en la primera publicación
1. **Publicación única** (lo hace el usuario): reglas e índices → funciones (confirmar el borrado de `expirarMembresiasVencidas`). Lleva **todo lo de 001-T12 a 001-T15** junto con lo ya hecho de 001/002. Requisito previo: `config/comision` creado en la consola sin `entradaEnVigor` ni `finMembresia`. **Después de publicar las funciones**, volver a guardar `pruebas` en la consola para que `onConfigComisionEscrita` lo copie (D-18), y comprobar en `conductores_estado/{uid}.pruebaDesde` de una cuenta de prueba. Para las versiones publicadas no cambia nada (rama vieja sin `finMembresia` = hoy).
2. 1.0.13 (001-T16 a 001-T20) aprobada en las dos tiendas, retenida.
3. Liberación al 100 % en las dos tiendas, con promociones avisadas y administradores revisando.
4. Con la 1.0.13 disponible en las dos tiendas: crear `update_title` y `update_message` con el texto general y subir `minimum_required_version` a "1.0.13".
5. Unas horas después (caché de hasta ~6 h): "Terminar membresías" en Configuración; comprobar la fecha en la fila.
6. "Activar comisión" cuando haya validados (si va antes del 5, también termina la membresía).
7. Wompi a producción. 8. Bonos tras la aprobación de Apple.

Si se libera la versión antes del paso 1, aceptar, contraofertar y validar fallan con el error de la función hasta publicar (caso límite de la spec). Volver atrás: hasta el paso 5 se pueden republicar las reglas y funciones anteriores; después no, porque `finMembresia` no se borra desde la app.

### 14.9 Requiere permiso o decisión del usuario
**Ya autorizado por la spec aprobada** (se recuerda, no se vuelve a preguntar): cambiar `firestore.rules` en la rama vieja (001 punto 1, 002 punto 1); el botón y la función `terminarMembresias` (001 punto 10); apagar las funciones de membresía desde el fin de la membresía (001 punto 2); el borrado de presencias de RF-65 (001 punto 3).

**AGENTS.md obliga a preguntar:**
1. Escribir en documentos existentes de `conductores_estado` desde dos sitios nuevos: `carreraActiva` con `previa` (D-16) y `pruebaDesde` (D-18). Es una colección nueva de esta salida, solo del servidor; no toca `usuarios` ni `solicitudes`.
2. Formato de `solicitudes`: sin claves nuevas ni cambios; las funciones de la fase previa escriben las mismas que hoy.
3. Tocar archivos legacy de `core/` (D-22, D-23).
4. Dependencias: ninguna nueva. Canales de notificación: ninguno nuevo (el aviso de identidad usa el de hoy).
5. Eliminar archivos: ninguno (solo código muerto dentro de archivos de las tareas).
6. Commits y publicación: los hace el usuario.

**Preguntas para el usuario:**
1. **Claves de Remote Config (D-23):** ¿(A) añadirlas al servicio legacy `core/services/app_remote_config_service.dart` (recomendado), o (B) migrar ese servicio a `data/services/remote_config/` con `conectividad_gate` como tarea aparte?
2. **`pruebas` en `config/comision` (D-24):** ¿(A) dejarlo legible para cualquiera con sesión en esta salida (recomendado) o (B) moverlo a `config/comision_pruebas`, solo para administradores (cambia las reglas)?
3. **Color crema (D-22):** ¿vale añadir `AppColores.cream` y `AppPalette.brandBackground` en el tema legacy?
4. **Paso manual de D-18:** ¿vale que, tras publicar las funciones, haya que volver a guardar `pruebas` en la consola? La otra opción es una función invocable (sin aviso en vivo).
5. **Texto de `crearRecarga` en la fase previa:** "Las recargas todavía no están disponibles." (solo lo vería una app modificada o de pruebas: la versión nueva no muestra "Mi saldo" en esa fase).
