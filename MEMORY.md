# MEMORY.md — Ride

Memoria entre sesiones, máximo ~50 líneas (resume o elimina lo que ya no aporte). Reglas → `AGENTS.md`.

## Estado actual
- v1.0.12+77 en Google Play y App Store, con usuarios reales. Trabajo en rama `dev`.
- Reestructuración: migrado todo menos `disponibilidad_conductores/`, `widgets/`, tema y fotos
  (`core/services/`). Falta probar en dispositivo casi todo, auth incluida (Apple, modo avión, admin).
- ◐ 001 (comisión prepago) + 002 (identidad del conductor), cambio del 2026-12-22: código completo,
  sin publicar (1.0.13). Falta lo manual: CA-45 a CA-55 (001), CA-25 a CA-33 (002), plan 14.6.
- ◐ 004 (identidad del cliente y tarjeta de propiedad): código completo, sin publicar (versión tras la
  1.0.13). 2026-12-24 (respuesta 31, D-34): sin casilla de mayoría (la revisa el abogado), toda
  autorización vale en los dos modos, la nota del cliente sale tras el globo.
  2026-12-25 (respuestas 32 a 34): el registro con tarjeta se aprueba también en modo cliente;
  el panel decide primero la identidad y luego el registro; rechazarlo borra solo lo que falla. Falta T10 y T15 (manual).
- ☐ 003 (primera carrera gratis): solo spec. Por publicar o probar: llegada en vivo (iPhone: `RideLiveActivity` y App Group en Xcode);
  penalización del 10 %; GPS con pantalla apagada.

## Publicar 001+002 (plan 001, sección 14.8; "Activar comisión" no se deshace)
0. Regla de Apple/Google sobre la pasarela; secretos Wompi de pruebas; `config/comision` (Wompi
   0.0265 + 700, IVA 0.19, `bonosActivos: false`, `pruebas`) sin `entradaEnVigor` ni `finMembresia`.
1. Reglas e índices → funciones (borrar `expirarMembresiasVencidas`); volver a guardar `pruebas`.
2. 1.0.13 aprobada y retenida. 3. Liberarla al 100 %. 4. `update_title`/`update_message` y
   `minimum_required_version` = 1.0.13. 5. Unas horas después: "Terminar membresías".
6. Con conductores validados: "Activar comisión". 7. Wompi a producción. 8. Bonos tras Apple.

## Publicar 004 (plan 004, sección 11; todo se deshace)
**Decisión del usuario (2026-12-25):** con la versión nueva se encienden "Exigir tarjeta", "Exigir
validación a clientes" y "Terminar membresías"; "Activar comisión" queda para después.
0. 1.0.13 al 100 % con su mínima; mejor con "Terminar membresías" hecho (la membresía no mira la
   tarjeta). Etiqueta de git de reglas y funciones de la 1.0.13. 1. Con las dos exigencias sin valor:
   índice → `firestore.rules` → `storage.rules` → funciones (el código actual, con D-34: con funciones
   de la 004 anteriores, un cliente con autorización de la 002 recibe `sin_mayoria`); revisar CA-23.
2. Cuentas de revisión. 3. Abogado, privacidad, Data safety / App Privacy. 4. Versión nueva con las
   exigencias apagadas. 5. Al 100 %: `update_*`, `minimum_required_version` = nueva y, en el mismo
   paso, "Exigir tarjeta". 6. Mínimo 6 h después: "Exigir validación a clientes". Nunca antes en prod.

## Decisiones (y por qué)
- Comisión: 5 % prepago (era 10 % hasta 2026-12-29; las specs aún dicen 10), mínimo $2.000; recargas 2k a 20k; la primera carrera no paga. Sin saldo
  recibe pero no acepta. Aceptar y contraofertar van por funciones invocables.
- Fase previa (hasta "Activar comisión"): aceptar exige identidad validada (motivo `identidad`).
  Identidad: la valida un administrador, 3 intentos; cambiar la foto = validar de nuevo.
- 004: llave `config/clientes.exigirIdentidad`; `config/comision.exigirTarjeta` solo por
  `cambiarExigenciaTarjeta`. `conductores_estado.tarjetaEnUso` (placa aprobada = en uso); al aceptar
  se compara la placa del momento (motivo `tarjeta`). Todo envío de tarjeta (y "Ser conductor") va por
  `tarjetaEnviar`, todo o nada; la 1.0.13 que escribe el perfil queda "sin tarjeta". Una decisión
  aprueba solo con `tarjetaVista` = su `envioId`; si no, suelta. Cambiar la placa pierde la aprobada
  (resp. 26); reenviar "Ser conductor" con la misma placa reutiliza la suelta (resp. 25). "Quitar
  conductor" borra las tarjetas. Fotos en `tarjetas/{uid}/{envioId}/`; barrido de huérfanas cada 30 min.
- Carro y moto se validan aparte (2026-12-26): foto, modelo y tarjeta de cada uno (`vehiculo_incompleto`,
  `placa_repetida`; `tarjetaDecidir` con `parte`). Cambiar foto o modelo aprobados devuelve la tarjeta
  a revisión con sus fotos (`tarjetas.{tipo}.vehiculo` = lo revisado); el color no.
- Cuenta (2026-12-29): cliente sin validar = globo la primera vez + cuadro en Cuenta (reemplaza la nota RF-37 en ese
  estado); validado, solo la insignia y la autorización se retira en Ajustes. Conductor: "Datos del conductor".
- Panel del admin (2026-12-25, sin probar en teléfono): "Por validar" con pestañas, listas de 10 en 10 (se
  bajan enteras), solicitudes en el mapa. Push por cada validación y solicitud (`functions/avisos_admin.js`);
  `usuarios/{admin}.avisarSolicitudes: false` deja solo las que nadie acepta (llega a los 3-5 min).
- 2026-12-25: tarifas carro 8.000/10.500/650 km, moto 4.000/5.000/550. "Ya llegué" hasta a 100 m. Terminar
  a más de 150 m del destino pide motivo (`motivoTerminacion`, `distanciaDestinoMetros`). Registros a medias:
  hasta 3 avisos (`functions/recordatorios.js`, en `tareasCada30Min`; `usuarios.registroConductorIniciadoAt`).
  Mensajes libres del admin: `enviarMensaje` (push sin ventana, a un tema o hasta 500 elegidos). Fijos, solo los
  de registro a medias. `usuarios.promos: false` = apagó las promociones; no recibe ninguno de los dos.
- "Solo prueba" (anuncios y promociones, 2026-12-29): `pruebaPara` + `venceReal`, con `venceEn` en 1970 para que
  las versiones instaladas no la muestren (igual un anuncio solo de conductores). Anuncios con `publico` y `ubicacion` {lat,lng,direccion}. Publicar reglas y funciones antes de usarlo. Mensajes del admin: canal `avisos_v1`.
- Mapa del cliente mientras espera (`TripMap.centerTarget`): recogida fija en el centro y el conductor viene desde
  arriba. "¿Qué opinas de Ride?" cada 5 viajes. La conciliación mira también las recargas rechazadas de 72 h.
- Contraoferta sin `pagos` (la solicitud abierta la leen otros conductores): entran al aceptarla, con el vehículo del
  perfil. Con "Exigir tarjeta" o la comisión, las reglas no dejan cambiar placa, foto ni modelo en el viaje.
- GPS del viaje (2026-12-29, sin publicar): todo en `solicitudes/{id}/vivo/posicion` si el viaje tiene `gpsVivo` (lo pone
  el cliente al pedirlo); si no, en `conductor.*`. Hacia la recogida, un envío cada 30 s (`sendInterval`) y `DriverMovement`
  anima entre puntos; en ruta, cada 60 s y en segundo plano (`onBoardSendInterval`), solo para la barra de la pantalla
  bloqueada: con la app abierta, el mapa del cliente usa el GPS de su teléfono si va en el vehículo (a 700 m). Con
  un cliente de versión vieja, el ritmo de antes. El mapa del conductor usa su GPS. Reglas y `onPosicionConductor` ("está cerca") antes que la app.
- Cambios de `solicitudes` (desplegado 2026-12-29): un solo disparador, `onSolicitudActualizada`; las tareas se
  registran con `alCambiarSolicitud`. Los 9 viejos ya se
  borraron: seguían activos y `onLlegadaEnVivo` cerraba la tarjeta del iPhone al subir.
- Avisos del viaje (2026-12-29): completado, o cancelado antes de ir en ruta, llevan `efimera` (`esEfimera`): los dibuja el
  sistema y la app los borra a los 5 s; el cancelado queda en la campana. Cancelado en ruta se queda en la barra.
- Ubicación "siempre": se explica una vez al conectarse (Google Play) y es obligatoria al aceptar un viaje.
- Calificaciones: solo sobre un viaje `completado`, una vez. El promedio del conductor lo escribe solo
  `onCalificacionRegistrada`; las reglas cierran el perfil y la copia del viaje, y solo el asignado termina el viaje.
- Remote Config en el legacy `core/services/`. Calificar es obligatorio. GPS en segundo plano hasta terminar el viaje.

## Aprendizajes y errores a evitar
- Casos de uso dependen de repositorios, nunca de services ni de UI (`arquitectura_capas_test`).
- No llamar `dispose()` de un `Command` en el `dispose()` del ViewModel: solo `removeListener`.
- `resumed` llega también tras un `inactive` corto: refrescar solo si antes hubo `paused`.
- `Future<void>` que devuelve directo un `add()`: `.timeout(onTimeout: () {})` falla siempre. Usar `async`/`await`.
- `request.resource.metadata` es `null` en producción sin metadatos propios (el emulador no lo reproduce).
- Un `set()` con `await` sin red no termina hasta que vuelve la conexión: ponerle `timeout`.
- Desconectado, el conductor no publica posición: el cliente lo vería disponible.
