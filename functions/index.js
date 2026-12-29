/**
 * Cloud Function: Enviar notificación push FCM al cliente cuando cambia
 * el estado de una solicitud en Firestore.
 *
 * Trigger: onUpdate en /solicitudes/{solicitudId}
 *
 * Flujo:
 * 1. Detecta que el campo 'estado' cambió
 * 2. Obtiene el ID del cliente desde el documento de la solicitud
 * 3. Busca el token FCM del cliente en Firestore
 * 4. Envía la notificación push vía FCM (que llega a APNs en iOS)
 */

const { onDocumentUpdated, onDocumentCreated, onDocumentWritten } = require("firebase-functions/v2/firestore");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, Timestamp, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { getStorage } = require("firebase-admin/storage");
const functionsV1 = require("firebase-functions/v1");
const { onRequest, onCall, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const {
  claveNotificacion,
  buildFcmMessage,
  buildRetiroMessage,
  esEfimera,
  CANALES,
} = require("./notificaciones");
const { diaYHoraColombia, resultadoNuevo } = require("./estadisticas");
const { unaVez, consumirCupo } = require("./limites");
const {
  RADIO_REPARTO_METROS,
  ANTICIPACION_PROGRAMADA_MS,
  debeRepartirDeNuevo,
  motivoDeVencimiento,
} = require("./busqueda");
const { calificacionNueva, esCalificable, acumular } = require("./calificaciones");
const { rolDe, esRegistroDeClienteCompletado } = require("./usuarios");
const {
  MAX_RECORDATORIOS,
  enviaComprobante,
  avisaMembresiaActivada,
  avisoActivacionConductor,
  recordatorioPara,
  siguenMembresias,
  decidirFinMembresia,
} = require("./membresias");
const { canceladoPorConductor, registrarCancelacion } = require("./sanciones");
const { procesarPenalizacion, seConservaCancelada } = require("./penalizaciones");
const asignacion = require("./asignacion");
const { ms, fallo, desde, modoNuevo, puedeRecibir, cambiosPruebas } = require("./condicion_conductor");
const {
  liquidar,
  debeSalir,
  pierdeRecibir,
  presenciasAQuitar,
  acreditarRecarga,
  cobroVencido,
} = require("./comisiones");
const wompi = require("./wompi");
const { SIN_ACEPTAR_MS, avisoSolicitud, avisoSinAceptar, tokensDeAdministradores } = require("./avisos_admin");
const identidad = require("./identidad");
const registro = require("./registro_conductor");
const tarjetas = require("./tarjetas");
const recordatorios = require("./recordatorios");
const { randomUUID } = require("node:crypto");
const {
  etapa: etapaEnVivo,
  debeActualizar: debeActualizarEnVivo,
  contenido: contenidoEnVivo,
  mensaje: mensajeEnVivo,
  mensajeIos: mensajeIosEnVivo,
  VELOCIDAD_M_POR_MIN,
} = require("./llegada_en_vivo");
const { tareas, alCambiarSolicitud, atenderCambio } = require("./cambios_solicitud");

/**
 * Único disparador de los cambios de una solicitud: corre todo lo registrado
 * con `alCambiarSolicitud`. No agregar otro `onDocumentUpdated` de
 * `solicitudes`: sumaría una ejecución por cada posición del conductor.
 */
exports.onSolicitudActualizada = onDocumentUpdated(
  { document: "solicitudes/{solicitudId}", region: "us-central1" },
  (event) => atenderCambio(event),
);

/**
 * Posición del conductor (`vivo/posicion`, uno cada 30 s). Es para el
 * mapa del cliente; aquí solo interesa mientras va a recogerlo, para el aviso
 * "está cerca" y la llegada en vivo. Las apps viejas la escriben en la
 * solicitud y pasan por `onSolicitudActualizada`.
 */
exports.onPosicionConductor = onDocumentWritten(
  { document: "solicitudes/{solicitudId}/vivo/{documento}", region: "us-central1" },
  async (event) => {
    const despues = event.data.after.data();
    if (event.params.documento !== "posicion" || !despues) return null;
    const { solicitudId } = event.params;
    const viaje = (await getFirestore().collection("solicitudes").doc(solicitudId).get()).data();
    const estado = viaje && normalizeEstado(viaje.estado);
    if (estado !== "asignado" && estado !== "en ruta") return null;
    const avisos = estado === "asignado" ? ["onConductorProximidadCliente", "onLlegadaEnVivo"] : ["onLlegadaEnVivo"];

    const con = (p) => ({
      data: () => (p ? { ...viaje, conductor: { ...viaje.conductor, lat: p.lat, lng: p.lng } } : viaje),
    });
    return atenderCambio(
      { id: event.id, params: { solicitudId }, data: { before: con(event.data.before.data()), after: con(despues) } },
      tareas.filter(([nombre]) => avisos.includes(nombre)),
    );
  },
);

/**
 * Destinatarios del aviso "Solicitud entrante" de cada solicitud.
 *
 * Colección aparte y NO legible por nadie desde el cliente (ver
 * `firestore.rules`): solo la escribe y la lee el Admin SDK.
 */
const COLECCION_NOTIFICADOS = "solicitudes_notificados";

/** Estados en los que una solicitud le aparece a los conductores. */
const ESTADOS_BUSCANDO = ["buscando", "pending", "pendiente"];
const { defineSecret } = require("firebase-functions/params");

// Key de Google Directions: vive solo en Secret Manager, nunca se compila en
// el cliente. Configurar con: firebase functions:secrets:set GOOGLE_DIRECTIONS_KEY
const googleDirectionsKey = defineSecret("GOOGLE_DIRECTIONS_KEY");

// Secreto compartido de `cancelarSolicitudPorCierreApp` (ver esa función más
// abajo). CancelSolicitudWorker.kt corre sin sesión de Firebase Auth (el
// proceso Dart/Flutter ya murió cuando WorkManager lo dispara), así que no
// puede mandar un ID token: la única identidad que puede probar es conocer
// este valor, compilado en el APK como constante nativa. No es tan fuerte
// como un ID token (extraíble descompilando el APK), pero cierra el hueco
// real: antes cualquiera con el par (solicitudId, clienteId) —visible para
// cualquier cuenta que se auto-declare conductor, ver firestore.rules— podía
// cancelar la solicitud de otro con un curl, sin ninguna prueba de identidad.
// Configurar con: firebase functions:secrets:set CANCEL_WORKER_SHARED_SECRET
// (mismo valor que CancelSolicitudWorker.kt:SHARED_SECRET).
const cancelWorkerSecret = defineSecret("CANCEL_WORKER_SHARED_SECRET");

// Wompi (spec 001 RF-52, RF-53, D-8): las cuatro llaves solo en Secret
// Manager. Pasar de pruebas a producción = cambiar estos valores y volver a
// publicar las funciones, no la app. Configurar cada una con:
// firebase functions:secrets:set WOMPI_PUBLIC_KEY (y las otras tres).
const wompiPublicKey = defineSecret("WOMPI_PUBLIC_KEY");
const wompiPrivateKey = defineSecret("WOMPI_PRIVATE_KEY");
const wompiIntegritySecret = defineSecret("WOMPI_INTEGRITY_SECRET");
const wompiEventsSecret = defineSecret("WOMPI_EVENTS_SECRET");

initializeApp();

/** `config/comision` (entrada en vigor, grupo de prueba, tarifa de Wompi). */
async function leerConfigComision(db) {
  return (await db.collection("config").doc("comision").get()).data() || null;
}

/**
 * Distancia en metros entre dos coordenadas (fórmula haversine).
 */
function haversineMeters(lat1, lng1, lat2, lng2) {
  const R = 6371000;
  const toRad = (v) => (v * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(a));
}

/**
 * Máximo de operaciones por `WriteBatch` en Firestore. Superarlo hace fallar
 * el commit ENTERO, no las operaciones sobrantes.
 */
const MAX_OPS_POR_BATCH = 500;

/**
 * Aplica [aplicarOp] sobre [docs] repartiéndolos en batches de 500.
 *
 * Antes se metían todos los documentos en un solo `batch.commit()`. Con pocos
 * documentos funciona, pero si el job queda caído un tiempo y se acumulan más
 * de 500 vencidos, el commit falla completo y el barrido no limpia NADA — y
 * como el backlog solo crece, no se recupera solo.
 *
 * Los lotes se envían en serie a propósito: en paralelo, un backlog grande
 * dispararía cientos de commits simultáneos contra el mismo rango de
 * documentos, con contención y riesgo de rate limiting.
 */
async function commitEnLotes(db, docs, aplicarOp) {
  for (let i = 0; i < docs.length; i += MAX_OPS_POR_BATCH) {
    const batch = db.batch();
    for (const doc of docs.slice(i, i + MAX_OPS_POR_BATCH)) {
      aplicarOp(batch, doc);
    }
    await batch.commit();
  }
}

/**
 * Extrae {lat, lng} de un punto guardado como GeoPoint (con .latitude/.longitude)
 * o como mapa plano {lat, lng}.
 */
function extractLatLng(value) {
  if (!value || typeof value !== "object") return null;
  if (typeof value.latitude === "number" && typeof value.longitude === "number") {
    return { lat: value.latitude, lng: value.longitude };
  }
  if (typeof value.lat === "number" && typeof value.lng === "number") {
    return { lat: value.lat, lng: value.lng };
  }
  return null;
}

/**
 * Punto de recogida del cliente. Soporta las distintas formas en que la app
 * lo guarda: ubicacion_inicial (GeoPoint), cliente.ubicacion, origen.
 */
function extractPickupPoint(data) {
  return (
    extractLatLng(data.ubicacion_inicial) ||
    extractLatLng(data.cliente && data.cliente.ubicacion) ||
    extractLatLng(data.origen) ||
    null
  );
}

/**
 * Posición actual del conductor dentro de la solicitud.
 */
function extractConductorPoint(data) {
  const conductor = data.conductor;
  if (!conductor || typeof conductor !== "object") return null;
  if (typeof conductor.lat === "number" && typeof conductor.lng === "number") {
    return { lat: conductor.lat, lng: conductor.lng };
  }
  return extractLatLng(conductor.ubicacion);
}

/**
 * Busca el token FCM de un cliente en `usuarios` (y como respaldo en `cliente`).
 */
async function getClienteFcmToken(db, clienteId) {
  try {
    const userDoc = await db.collection("usuarios").doc(clienteId).get();
    if (userDoc.exists && userDoc.data().fcmToken) {
      return userDoc.data().fcmToken;
    }
  } catch (err) {
    console.error("Error buscando token en usuarios:", err);
  }

  try {
    const clienteDoc = await db.collection("cliente").doc(clienteId).get();
    if (clienteDoc.exists && clienteDoc.data().fcmToken) {
      return clienteDoc.data().fcmToken;
    }
  } catch (err) {
    console.error("Error buscando token en cliente:", err);
  }

  return null;
}

/**
 * Mapeo de estados a mensajes de notificación.
 * El título y cuerpo se envían como payload de la notificación push.
 */
const ESTADO_MENSAJES = {
  asignado: {
    title: "🚗 Conductor asignado",
    body: "Un conductor ha aceptado tu viaje. ¡Prepárate!",
  },
  "en espera": {
    title: "⏳ Esperando confirmación",
    body: "El conductor está esperando tu confirmación para iniciar el viaje.",
  },
  "en ruta": {
    title: "🚕 Viaje iniciado",
    body: "El viaje ha comenzado. ¡Disfruta el recorrido!",
  },
  completado: {
    title: "✅ Viaje completado",
    body: "Tu viaje ha finalizado. ¡Gracias por usar Ride!",
  },
  cancelado: {
    title: "❌ Viaje cancelado",
    body: "El viaje fue cancelado. Puedes solicitar uno nuevo.",
  },
  "sin respuesta": {
    title: "⚠️ Sin respuesta",
    body: "La solicitud quedó sin respuesta y fue cancelada.",
  },
};

const MENSAJE_PROGRAMADA_ACTIVADA = {
  title: "🚕 Buscando tu conductor",
  body: "Ya estamos buscando conductor para tu viaje programado.",
};

const MENSAJE_SIN_CONDUCTOR = {
  title: "Sin conductores disponibles",
  body: "No encontramos conductor para tu viaje. Puedes intentar de nuevo.",
};

const MENSAJE_CANCELADO_POR_CONDUCTOR = {
  title: "❌ Viaje cancelado",
  body: "El conductor canceló el viaje. Puedes solicitar uno nuevo.",
};

/**
 * Normaliza el estado para coincidir con las claves del mapeo.
 */
function normalizeEstado(raw) {
  if (!raw || typeof raw !== "string") return "";
  const s = raw.toLowerCase().trim().replace(/_/g, " ").replace(/-/g, " ");

  if (s.includes("en ruta") || s.includes("enruta")) return "en ruta";
  if (s.includes("en espera") || s.includes("enespera")) return "en espera";
  if (s.includes("asignado") || s.includes("assigned")) return "asignado";
  if (s.includes("cancel")) return "cancelado";
  if (s.includes("sin respuesta") || s.includes("sinrespuesta")) return "sin respuesta";
  if (s.includes("complet") || s.includes("finaliz")) return "completado";

  return s;
}

/**
 * Extrae el ID del cliente desde el documento de la solicitud.
 * Soporta múltiples estructuras de datos.
 */
function extractClienteId(data) {
  // Estructura anidada: { cliente: { id: "...", uid: "..." } }
  if (data.cliente && typeof data.cliente === "object") {
    const id = data.cliente.id || data.cliente.uid || data.cliente.clienteId;
    if (id) return id;
  }
  // Campos planos
  return data.clienteId || data.userId || data.cliente_id || data.id_cliente || null;
}

/**
 * ID del conductor asignado: solo `conductor.id`, el que protegen las reglas.
 * Con otras claves, el cliente podía poner de conductor a cualquiera.
 */
function extractConductorId(data) {
  return (data.conductor && data.conductor.id) || null;
}

/**
 * Busca el token FCM de un conductor. Los conductores viven en `usuarios`
 * (mismo patrón que los clientes, distinguidos por `rol: 'conductor'`).
 */
async function getConductorFcmToken(db, conductorId) {
  try {
    const doc = await db.collection("usuarios").doc(conductorId).get();
    if (doc.exists && doc.data().fcmToken) {
      return doc.data().fcmToken;
    }
  } catch (err) {
    console.error("Error buscando token de conductor en usuarios:", err);
  }
  return null;
}

/**
 * Mensajes para el conductor cuando el CLIENTE provoca el cambio de estado
 * (confirma que va en camino al vehículo, o cancela el viaje). El resto de
 * estados los provoca el propio conductor desde su app, así que no necesita
 * que se le reenvíe push de su propia acción.
 */
const ESTADO_MENSAJES_CONDUCTOR = {
  "en camino": {
    title: "🚶 Cliente en camino",
    body: "El cliente confirmó que va en camino al vehículo.",
  },
  cancelado: {
    title: "❌ Viaje cancelado",
    body: "El cliente canceló el viaje.",
  },
};

/**
 * Cloud Function: Notifica por push al CONDUCTOR asignado cuando el cliente
 * confirma que va en camino o cancela el viaje. Simétrico a
 * [onSolicitudEstadoChange] (que notifica al cliente) — sin esto, el
 * conductor solo se enteraba vía notificación local mientras su app seguía
 * viva (foreground o los pocos segundos antes de que Android/iOS congelen
 * el proceso en background).
 */
/**
 * Suma la cancelación en `sanciones_conductores/{uid}` y, si pasa del límite,
 * fija `bloqueadoHasta`. En transacción: dos cancelaciones casi simultáneas
 * no deben pisarse el conteo.
 */
async function sumarCancelacionConductor(event, conductorId) {
  try {
    if (!(await unaVez(event, "sumarCancelacionConductor"))) return;
    const db = getFirestore();
    const ref = db.collection("sanciones_conductores").doc(conductorId);
    const bloqueo = await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      const previas = snap.exists ? snap.data().cancelaciones : [];
      const r = registrarCancelacion(previas, Date.now());
      const cambios = {
        cancelaciones: r.cancelaciones,
        actualizadoEn: FieldValue.serverTimestamp(),
      };
      // Un admin pudo pausarlo por más tiempo (`pausadoPor`): no se acorta.
      const vigente = snap.exists ? snap.data().bloqueadoHasta?.toMillis?.() ?? 0 : 0;
      if (r.bloqueadoHasta && r.bloqueadoHasta > vigente) {
        cambios.bloqueadoHasta = Timestamp.fromMillis(r.bloqueadoHasta);
        cambios.pausadoPor = FieldValue.delete();
      }
      tx.set(ref, cambios, { merge: true });
      return r.bloqueadoHasta;
    });
    if (bloqueo) {
      console.log(`⏸️ Conductor ${conductorId} en pausa por cancelaciones hasta ${new Date(bloqueo).toISOString()}.`);
    }
  } catch (err) {
    console.error(`❌ Error sumando cancelación del conductor ${conductorId}: ${err.message}`);
  }
}

/**
 * Cobro de la carrera [solicitudId] al terminar (spec 001 RF-7 a RF-13,
 * RF-44, D-5, D-6): en una transacción lee `conductores_estado/{uid}`, la
 * solicitud y `movimientos/comision_{id}`, y aplica `comisiones.liquidar`.
 * Crear ese movimiento es la marca de cobrada (RF-9), así que repetir el
 * evento no cobra dos veces; por eso no usa `unaVez`, que deja pasar el
 * evento si no puede marcarlo. Cancelada o sin respuesta: suelta la carrera.
 * La usa también la tarea programada (reintento de RF-13, 001-T6).
 */
async function liquidarCarrera(db, conductorId, solicitudId, { config, ahora } = {}) {
  const estadoRef = db.collection("conductores_estado").doc(conductorId);
  const movRef = estadoRef.collection("movimientos").doc(`comision_${solicitudId}`);
  return db.runTransaction(async (tx) => {
    const estado = (await tx.get(estadoRef)).data();
    // Lo normal antes de la entrada en vigor: una lectura y nada más.
    if (!estado || !estado.carreraActiva || estado.carreraActiva.id !== solicitudId) return null;
    // [config]: la ya leída por la tarea programada; si no, se lee aquí.
    const conConfig = config === undefined;
    const [solSnap, movSnap, configSnap] = await tx.getAll(
      db.collection("solicitudes").doc(solicitudId),
      movRef,
      ...(conConfig ? [db.collection("config").doc("comision")] : []),
    );
    const r = liquidar(estado, { id: solicitudId, ...(solSnap.data() || {}) }, {
      estadoSolicitud: solSnap.exists ? asignacion.normalizarEstado(solSnap.get("estado") ?? solSnap.get("status")) : null,
      cobrado: movSnap.exists,
      desde: desde(conConfig ? configSnap.data() : config, conductorId),
    });
    if (!r) {
      // Reintento de la tarea con [ahora]: a las 72 h, a revisión en esta misma transacción.
      if (ahora != null) marcarSiVencido(tx, estadoRef, estado, solicitudId, ahora);
      return null;
    }
    if (r.movimiento) tx.create(movRef, { ...r.movimiento.datos, creadoEn: FieldValue.serverTimestamp() });
    tx.update(estadoRef, r.cambios);
    return r;
  });
}

/**
 * Si la `carreraActiva` sigue siendo [solicitudId] y lleva 72 h sin
 * liquidarse, queda `porRevisar` y la tarea deja de reintentarla (RF-13).
 */
function marcarSiVencido(tx, estadoRef, estado, solicitudId, ahora) {
  if (!estado || !estado.carreraActiva || estado.carreraActiva.id !== solicitudId) return;
  if (!cobroVencido(estado, ahora)) return;
  tx.update(estadoRef, { porRevisar: true, "carreraActiva.revisar": true });
  console.warn(`⚠️ Cobro de ${solicitudId} (conductor ${estadoRef.id}) sin aplicar en 72 h: queda para revisión.`);
}

/** RF-13: cada fallo del cobro queda contado en `carreraActiva.fallos`. */
async function contarFalloCobro(db, conductorId, solicitudId, err) {
  console.error(`❌ Cobro de ${solicitudId} (conductor ${conductorId}) sin aplicar: ${err.message}`);
  const ref = db.collection("conductores_estado").doc(conductorId);
  try {
    await db.runTransaction(async (tx) => {
      const activa = (await tx.get(ref)).get("carreraActiva");
      if (activa && activa.id === solicitudId) {
        tx.update(ref, { "carreraActiva.fallos": FieldValue.increment(1) });
      }
    });
  } catch (e) {
    console.error(`❌ No se pudo contar el fallo del cobro de ${solicitudId}: ${e.message}`);
  }
}

const ESTADOS_TERMINALES = ["completado", "cancelado", "sin respuesta"];

alCambiarSolicitud(
  "onSolicitudEstadoChangeConductor",
  async (event) => {
    const beforeData = event.data.before.data();
    const afterData = event.data.after.data();
    if (!beforeData || !afterData) return null;

    const estadoAnterior = normalizeEstado(beforeData.estado || beforeData.status || "");
    const estadoNuevo = normalizeEstado(afterData.estado || afterData.status || "");
    if (estadoAnterior === estadoNuevo) return null;

    const conductorId = extractConductorId(afterData);
    if (conductorId && ESTADOS_TERMINALES.includes(estadoNuevo)) {
      const db = getFirestore();
      await liquidarCarrera(db, conductorId, event.params.solicitudId)
        .catch((err) => contarFalloCobro(db, conductorId, event.params.solicitudId, err));
    }

    const mensaje = ESTADO_MENSAJES_CONDUCTOR[estadoNuevo];
    if (!mensaje) return null;
    if (!conductorId) return null;

    // Canceló el propio conductor: no se le manda push de su propia acción
    // (y el texto "El cliente canceló" sería falso). En su lugar se cuenta
    // la cancelación para la pausa de 15 min (ver `sanciones.js`).
    if (estadoNuevo === "cancelado" && canceladoPorConductor(afterData)) {
      await sumarCancelacionConductor(event, conductorId);
      return null;
    }

    const db = getFirestore();
    const fcmToken = await getConductorFcmToken(db, conductorId);
    if (!fcmToken) {
      console.log(`No se encontró token FCM para el conductor: ${conductorId}`);
      return null;
    }

    const efimera = esEfimera(estadoAnterior, estadoNuevo);
    const message = buildFcmMessage({
      token: fcmToken,
      title: mensaje.title,
      body: mensaje.body,
      type: "trip_status_change",
      entidad: event.params.solicitudId,
      extraData: {
        solicitudId: event.params.solicitudId,
        estado: estadoNuevo,
        ...(efimera ? { efimera: "1" } : {}),
      },
    });

    try {
      if (!(await unaVez(event, "onSolicitudEstadoChangeConductor"))) return null;
      const response = await getMessaging().send(message);
      console.log(`✅ Notificación enviada al conductor ${conductorId}: ${response}`);
    } catch (err) {
      console.error(`❌ Error enviando notificación a conductor: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: notifica por push al CONDUCTOR asignado cuando el cliente
 * cambia el método de pago a mitad de viaje (`MetodoPagoView`, sin guarda
 * por estado — puede pasar en cualquier tramo). Antes eso era completamente
 * silencioso para el conductor: `onSolicitudEstadoChangeConductor` solo
 * dispara con un cambio de `estado`, y el chip de `TripDetailsSheet` del
 * lado Flutter solo se leía al abrir el sheet.
 *
 * El campo tiene dos claves posibles en el documento (`metodoPago` /
 * `paymentMethod`, ver `metodo_pago_view.dart` y `ViajeModel.fromMap`), así
 * que se leen ambas con el mismo fallback que usa el cliente Flutter.
 */
alCambiarSolicitud(
  "onMetodoPagoCambiado",
  async (event) => {
    const beforeData = event.data.before.data();
    const afterData = event.data.after.data();
    if (!beforeData || !afterData) return null;

    const metodoAntes = (beforeData.metodoPago || beforeData.paymentMethod || "")
      .toString()
      .trim();
    const metodoAhora = (afterData.metodoPago || afterData.paymentMethod || "")
      .toString()
      .trim();

    // Sin método previo no hay "cambio" que avisar (es la primera escritura,
    // al crear la solicitud). Comparación insensible a mayúsculas: mismo
    // criterio que el aviso in-app del lado Flutter
    // (`ViajeConductorViewModel._detectarCambioMetodoPago`).
    if (!metodoAntes || !metodoAhora) return null;
    if (metodoAntes.toLowerCase() === metodoAhora.toLowerCase()) return null;

    const estadoNuevo = normalizeEstado(afterData.estado || afterData.status || "");
    if (["completado", "cancelado", "sin respuesta"].includes(estadoNuevo)) {
      return null;
    }

    const conductorId = extractConductorId(afterData);
    if (!conductorId) return null;

    const db = getFirestore();
    const fcmToken = await getConductorFcmToken(db, conductorId);
    if (!fcmToken) {
      console.log(`No se encontró token FCM para el conductor: ${conductorId}`);
      return null;
    }

    const message = buildFcmMessage({
      token: fcmToken,
      title: "💳 Cambió el método de pago",
      body: `El cliente actualizó su forma de pago a "${metodoAhora}".`,
      type: "payment_method_change",
      entidad: event.params.solicitudId,
      extraData: { solicitudId: event.params.solicitudId, metodoPago: metodoAhora },
    });

    try {
      if (!(await unaVez(event, "onMetodoPagoCambiado"))) return null;
      const response = await getMessaging().send(message);
      console.log(`✅ Notificación de cambio de pago enviada al conductor ${conductorId}: ${response}`);
    } catch (err) {
      console.error(`❌ Error enviando notificación de cambio de pago: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function v2 — se dispara cuando un documento en /solicitudes cambia.
 */
alCambiarSolicitud(
  "onSolicitudEstadoChange",
  async (event) => {
    const beforeData = event.data.before.data();
    const afterData = event.data.after.data();

    if (!beforeData || !afterData) {
      console.log("Datos incompletos, saltando.");
      return null;
    }

    // Obtener estados normalizados
    const estadoAnterior = normalizeEstado(
      beforeData.estado || beforeData.status || ""
    );
    const estadoNuevo = normalizeEstado(
      afterData.estado || afterData.status || ""
    );

    // Solo proceder si el estado realmente cambió
    if (estadoAnterior === estadoNuevo) {
      return null;
    }

    console.log(
      `Solicitud ${event.params.solicitudId}: ${estadoAnterior} → ${estadoNuevo}`
    );

    // Va aquí y no en un trigger propio: `solicitudes` cambia con cada punto
    // del GPS y cada trigger extra se cobra. Si falla, el viaje se cobra normal
    // y el aviso sale igual.
    try {
      await procesarPenalizacion(getFirestore(), {
        solicitudId: event.params.solicitudId,
        estadoAnterior,
        estadoNuevo,
        data: afterData,
        normalizar: normalizeEstado,
        unaVez: () => unaVez(event, "anotarPenalizacion"),
        ahora: Timestamp.now(),
      });
    } catch (err) {
      console.error(`❌ Penalización de ${event.params.solicitudId}: ${err.message}`);
    }

    // Verificar si tenemos un mensaje configurado para este estado
    // Cancelar un viaje programado lo hace el propio cliente desde su inicio:
    // no hay nada que avisarle.
    if (estadoAnterior === "programada" && estadoNuevo === "cancelado") {
      return null;
    }
    let mensaje = ESTADO_MENSAJES[estadoNuevo];
    if (estadoAnterior === "programada" && estadoNuevo === "buscando") {
      mensaje = MENSAJE_PROGRAMADA_ACTIVADA;
    } else if (estadoNuevo === "cancelado" && canceladoPorConductor(afterData)) {
      mensaje = MENSAJE_CANCELADO_POR_CONDUCTOR;
    } else if (estadoNuevo === "cancelado" && afterData.cancelReason === "sin_conductor") {
      mensaje = MENSAJE_SIN_CONDUCTOR;
    }
    if (!mensaje) {
      console.log(`Sin mensaje configurado para estado: "${estadoNuevo}"`);
      return null;
    }

    // Extraer ID del cliente
    const clienteId = extractClienteId(afterData);
    if (!clienteId) {
      console.log("No se pudo extraer clienteId del documento");
      return null;
    }

    // Buscar el token FCM del cliente
    const db = getFirestore();
    let fcmToken = null;

    // Primero buscar en `usuarios`
    try {
      const userDoc = await db.collection("usuarios").doc(clienteId).get();
      if (userDoc.exists) {
        fcmToken = userDoc.data().fcmToken;
      }
    } catch (err) {
      console.error("Error buscando en usuarios:", err);
    }

    // Si no está en usuarios, buscar en `cliente`
    if (!fcmToken) {
      try {
        const clienteDoc = await db
          .collection("cliente")
          .doc(clienteId)
          .get();
        if (clienteDoc.exists) {
          fcmToken = clienteDoc.data().fcmToken;
        }
      } catch (err) {
        console.error("Error buscando en cliente:", err);
      }
    }

    if (!fcmToken) {
      console.log(`No se encontró token FCM para el cliente: ${clienteId}`);
      return null;
    }

    // Enviar notificación push vía FCM
    // Configuración específica para iOS (APNs)
    const efimera = esEfimera(estadoAnterior, estadoNuevo);
    const fcmMessage = buildFcmMessage({
      token: fcmToken,
      title: mensaje.title,
      body: mensaje.body,
      type: "trip_status_change",
      entidad: event.params.solicitudId,
      // Cada búsqueda es otra solicitud: con su propia clave, cancelar cinco
      // veces dejaba cinco avisos iguales. Uno por cliente, el más reciente.
      claveBandeja:
        estadoAnterior === "buscando" && estadoNuevo === "cancelado"
          ? claveNotificacion("busqueda_cancelada", clienteId)
          : undefined,
      extraData: {
        solicitudId: event.params.solicitudId,
        estado: estadoNuevo,
        ...(efimera ? { efimera: "1" } : {}),
      },
    });

    try {
      if (!(await unaVez(event, "onSolicitudEstadoChange"))) return null;
      const response = await getMessaging().send(fcmMessage);
      console.log(
        `✅ Notificación enviada al cliente ${clienteId}: ${response}`
      );
    } catch (err) {
      console.error(`❌ Error enviando notificación: ${err.message}`);

      // Si el token es inválido, limpiarlo para no gastar recursos
      if (
        err.code === "messaging/invalid-registration-token" ||
        err.code === "messaging/registration-token-not-registered"
      ) {
        console.log(`Limpiando token inválido de ${clienteId}`);
        try {
          await db
            .collection("usuarios")
            .doc(clienteId)
            .update({ fcmToken: null });
        } catch (_) { }
      }
    }

    return null;
  }
);

/**
 * Reúne los tokens FCM de todos los administradores.
 * Busca en la colección `administradores` y en `usuarios` con rol admin.
 * [opciones]: las de `tokensDeAdministradores`.
 */
async function getAdminTokens(db, opciones) {
  const leer = async (consulta, que) => {
    try {
      return (await consulta.get()).docs.map((d) => ({ id: d.id, data: d.data() }));
    } catch (err) {
      console.error(`Error leyendo ${que}:`, err);
      return [];
    }
  };
  const [viejos, usuarios] = await Promise.all([
    leer(db.collection("administradores"), "administradores"),
    leer(db.collection("usuarios").where("rol", "in", ["admin", "administrador"]), "usuarios administradores"),
  ]);
  return tokensDeAdministradores(viejos, usuarios, opciones);
}

/** Push a los administradores; un fallo solo queda en el registro. [mensaje]: el de `buildFcmMessage`. */
async function avisarAdministradores(db, mensaje, opciones) {
  try {
    const tokens = await getAdminTokens(db, opciones);
    if (tokens.length > 0) await getMessaging().sendEachForMulticast(buildFcmMessage({ tokens, ...mensaje }));
  } catch (err) {
    console.error(`❌ Aviso ${mensaje.type} a los administradores: ${err.message}`);
  }
}

/** Un cliente pide un viaje: a los administradores que no lo apagaron. */
async function avisarSolicitudNueva(event, data) {
  if (!(await unaVez(event, "avisarSolicitudNueva"))) return;
  await avisarAdministradores(
    getFirestore(),
    {
      ...avisoSolicitud(data),
      type: "solicitud_admin",
      entidad: event.params.solicitudId,
      extraData: { solicitudId: event.params.solicitudId },
    },
    { soloSiQuiere: true },
  );
}

/**
 * Cloud Function: Notifica a los conductores cercanos cuando se crea una
 * solicitud nueva (estado "buscando"). Es el equivalente push del listener
 * en tiempo real de InicioConductorViewModel — ese listener solo funciona
 * con la app abierta; esta función llega aunque el conductor tenga la app
 * cerrada o esté usando otra app (Android/iOS), vía FCM/APNs.
 */
exports.onNuevaSolicitudCreada = onDocumentCreated(
  {
    document: "solicitudes/{solicitudId}",
    region: "us-central1",
  },
  async (event) => {
    const data = event.data.data();
    if (!data) return null;

    const estado = (data.estado || data.status || "").toString().toLowerCase().trim();
    if (!ESTADOS_BUSCANDO.includes(estado)) {
      return null;
    }

    await Promise.all([
      repartirSolicitud(event, data, "onNuevaSolicitudCreada"),
      avisarSolicitudNueva(event, data),
    ]);
    return null;
  }
);

/** A cuántos conductores se avisó: la app del cliente lo muestra como progreso
 * de la búsqueda. `update` y no `set`: si la solicitud ya se borró, falla en
 * vez de resucitarla (ver el comentario de `COLECCION_NOTIFICADOS`). */
async function registrarNotificados(db, solicitudId, cantidad) {
  await db
    .collection("solicitudes")
    .doc(solicitudId)
    .update({ conductoresNotificados: cantidad })
    .catch((err) =>
      console.error(`No se pudo guardar conductoresNotificados: ${err.message}`)
    );
}

/** `getAll` de [uids] en [coleccion], de a 100; un lote que falla se salta. */
async function leerPorLotes(db, coleccion, uids) {
  const docs = [];
  for (let i = 0; i < uids.length; i += 100) {
    try {
      docs.push(...(await db.getAll(...uids.slice(i, i + 100).map((uid) => db.collection(coleccion).doc(uid)))));
    } catch (err) {
      console.error(`Error leyendo ${coleccion}:`, err);
    }
  }
  return docs;
}

/** Avisa a los conductores conectados, disponibles y cercanos a [data]. */
async function repartirSolicitud(event, data, nombreEvento) {
    const pickup = extractPickupPoint(data);
    if (!pickup) {
      console.log("Solicitud sin ubicación de recogida, no se puede notificar.");
      return null;
    }

    const tipoVehiculoSolicitado = (data.tipoVehiculo || "").toString().toLowerCase().trim();
    const db = getFirestore();

    // Buscamos conductores "conectado" y "disponible" por separado (son
    // banderas equivalentes usadas indistintamente en distintas versiones
    // de la app) y los unimos por id para no duplicar.
    const candidatos = new Map();
    for (const campo of ["disponible", "conectado"]) {
      try {
        const snap = await db
          .collection("usuarios")
          .where("rol", "==", "conductor")
          .where(campo, "==", true)
          .get();
        snap.forEach((doc) => candidatos.set(doc.id, doc.data()));
      } catch (err) {
        console.error(`Error consultando conductores (${campo}):`, err);
      }
    }

    if (candidatos.size === 0) {
      console.log("No hay conductores conectados para notificar.");
      await registrarNotificados(db, event.params.solicitudId, 0);
      return null;
    }

    // La posición del conductor NO vive en `usuarios/{uid}.ubicacion`: ese
    // campo no lo escribe nadie (`FirebaseService.guardarUbicacionConductor`
    // no tiene llamadores y `TrackingService.enviarUbicacion` se niega
    // explícitamente a escribir GPS en el doc de usuario). El único lugar con
    // la posición es `conductores_conectados/{uid}`, que es lo que escribe
    // `InicioConductorViewmodel.guardarUbicacionConectado`.
    //
    // Mientras se leyó el campo inexistente, `extractLatLng` devolvía null
    // para TODOS los conductores y esta función terminaba siempre en
    // "Ningún conductor conectado está dentro del radio de 3 km": ningún
    // conductor recibía jamás un aviso de solicitud nueva.
    const uids = [...candidatos.keys()];
    const ahoraMs = Date.now();
    const [conectados, config] = await Promise.all([
      leerPorLotes(db, "conductores_conectados", uids),
      // Sin la configuración se avisa igual (como antes de la entrada en vigor).
      leerConfigComision(db).catch((err) => {
        console.error("Error leyendo config/comision:", err);
        return null;
      }),
    ]);
    const ubicacionesPorUid = new Map();
    for (const doc of conectados) {
      if (!doc.exists) continue;
      const pos = extractLatLng((doc.data() || {}).ubicacion);
      if (pos) ubicacionesPorUid.set(doc.id, pos);
    }

    // Primero lo que no cuesta lecturas: tipo de vehículo, token y radio.
    const enRadio = [];
    for (const [uid, conductorData] of candidatos) {
      const tipoConductor = (conductorData.tipoVehiculo || "").toString().toLowerCase().trim();
      if (tipoVehiculoSolicitado && tipoConductor && tipoConductor !== tipoVehiculoSolicitado) {
        continue;
      }
      // Deshabilitado en su perfil: fuera ya, sin lecturas (D-17). En la fase
      // previa no se lee `conductores_estado`, y quien nunca fue aprobado no
      // tiene la copia.
      if (conductorData.deshabilitado === true) continue;
      const ubicacion = ubicacionesPorUid.get(uid);
      if (!ubicacion || !conductorData.fcmToken) continue;

      const distancia = haversineMeters(pickup.lat, pickup.lng, ubicacion.lat, ubicacion.lng);
      // Mismo radio que la lista visible en la app del conductor.
      if (distancia <= RADIO_REPARTO_METROS) {
        enRadio.push({ uid, token: conductorData.fcmToken, distancia });
      }
    }

    // De esos, fuera los que están en pausa por cancelaciones
    // (`sanciones_conductores`; las reglas además les impiden aceptar) y, en
    // modo nuevo (spec 001 RF-16, RF-66; 002 RF-2), los que no pueden recibir
    // según `conductores_estado` (el saldo no cuenta). Si una lectura falla,
    // se avisa igual: el aviso no dice nada del cliente y las reglas no le
    // dejan leer ni aceptar la solicitud a quien no puede recibir.
    const porRevisar = enRadio.map((c) => c.uid);
    const [sanciones, estados] = await Promise.all([
      leerPorLotes(db, "sanciones_conductores", porRevisar),
      leerPorLotes(db, "conductores_estado", porRevisar.filter((uid) => modoNuevo(config, uid, ahoraMs))),
    ]);
    const fuera = new Set();
    for (const doc of sanciones) {
      const hasta = doc.exists ? doc.data().bloqueadoHasta : null;
      if (hasta && typeof hasta.toMillis === "function" && hasta.toMillis() > ahoraMs) fuera.add(doc.id);
    }
    for (const doc of estados) {
      if (debeSalir(config, doc.id, doc.data(), ahoraMs)) fuera.add(doc.id);
    }
    const cercanos = enRadio.filter((c) => !fuera.has(c.uid));

    if (cercanos.length === 0) {
      console.log(
        `Ningún conductor conectado está dentro de ${RADIO_REPARTO_METROS} m.`
      );
      await registrarNotificados(db, event.params.solicitudId, 0);
      return null;
    }

    cercanos.sort((a, b) => a.distancia - b.distancia);
    const destinatarios = cercanos.slice(0, 20);
    const tokens = destinatarios.map((c) => c.token);

    const title = "Solicitud entrante";
    const body = "Un cliente cerca de ti necesita servicio";

    // La clave de deduplicación es el CLIENTE, no la solicitud: si el mismo
    // cliente cancela y vuelve a pedir, el aviso nuevo REEMPLAZA al viejo en
    // la bandeja del conductor en vez de apilarse.
    //
    // `soloData: true` deja el push sin `notification{}` de nivel superior,
    // así en Android lo dibuja la app con `notifId` y se puede BORRAR cuando
    // la solicitud muere (ver `onSolicitudDejaDeBuscar`). En iOS se sigue
    // viendo, porque el texto viaja en `apns.payload.aps.alert`.
    const clienteIdSolicitud = extractClienteId(data);
    const message = buildFcmMessage({
      tokens,
      title,
      body,
      type: "nueva_solicitud",
      entidad: clienteIdSolicitud || event.params.solicitudId,
      // `clienteId` viaja también en `data` porque es la clave con la que la
      // app recuerda qué avisos tiene mostrados (`AvisosSolicitudStore`) para
      // poder limpiarlos aunque el push de retirada nunca llegue.
      extraData: {
        solicitudId: event.params.solicitudId,
        clienteId: clienteIdSolicitud || event.params.solicitudId,
      },
      soloData: true,
    });

    // A quiénes hay que avisarles cuando la solicitud muera. Se escribe ANTES
    // de enviar y no después: si la solicitud se cancela entre el envío y la
    // escritura, `onSolicitudDejaDeBuscar` corre con la lista todavía vacía y
    // nadie retira nunca nada.
    //
    // Va en su propia colección y no en la solicitud por dos razones: las
    // reglas dejan a CUALQUIER conductor leer una solicitud en `buscando`, y
    // ahí la lista expondría los uids de hasta 20 conductores conectados; y
    // un `set(merge)` sobre la solicitud podía RESUCITAR el documento si el
    // cliente ya lo había borrado (el flujo de cancelación lo borra).
    await db
      .collection(COLECCION_NOTIFICADOS)
      .doc(event.params.solicitudId)
      .set(
        {
          // arrayUnion: en un segundo reparto (cambio de vehículo) hay que
          // poder retirarle el aviso también a los del primero.
          uids: FieldValue.arrayUnion(...destinatarios.map((c) => c.uid)),
          notifClave: message.data.notifClave,
          clienteId: clienteIdSolicitud || event.params.solicitudId,
          createdAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      )
      .catch((err) =>
        console.error(`No se pudo guardar destinatarios: ${err.message}`)
      );

    try {
      if (!(await unaVez(event, nombreEvento))) return null;
      const resp = await getMessaging().sendEachForMulticast(message);
      console.log(
        `✅ Notif. nueva solicitud: ${resp.successCount}/${tokens.length} conductores notificados.`
      );
      await registrarNotificados(db, event.params.solicitudId, resp.successCount);

      // Antes ningún `sendEachForMulticast` miraba los errores por token, así
      // que los tokens muertos se acumulaban para siempre y cada envío
      // arrastraba destinatarios inexistentes.
      const tokensMuertos = [];
      resp.responses.forEach((r, i) => {
        if (r.success) return;
        const code = r.error && r.error.code;
        if (
          code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token"
        ) {
          tokensMuertos.push(destinatarios[i].uid);
        }
      });

      await Promise.all(
        tokensMuertos.map((uid) =>
          db
            .collection("usuarios")
            .doc(uid)
            .update({ fcmToken: FieldValue.delete() })
            .catch(() => null)
        )
      );
    } catch (err) {
      console.error(`❌ Error enviando notif. de nueva solicitud: ${err.message}`);
    }

    return null;
}

/**
 * Cloud Function: retira de la bandeja de los conductores la notificación
 * "Solicitud entrante" cuando esa solicitud deja de estar disponible.
 *
 * `onNuevaSolicitudCreada` le avisa a hasta 20 conductores en 4 km, pero hasta
 * ahora a esos 19 que no la tomaron NUNCA les llegaba nada cuando la solicitud
 * se cancelaba o la aceptaba otro: el único aviso de cancelación al conductor
 * (`onSolicitudEstadoChangeConductor`) exige un `conductorId` asignado, que en
 * una solicitud en `buscando` es `null`. La notificación se quedaba en la
 * bandeja invitando a un viaje que ya no existe.
 *
 * Cubre los cuatro caminos de salida, porque mira la transición de estado y no
 * quién la provocó: cancelación del cliente, autocancelado por inactividad, el
 * barrido `cancelarSolicitudesBuscandoInactivas`, y la asignación a otro.
 *
 * El mensaje es un push silencioso (`buildRetiroMessage`). Android NO entrega
 * data-only si el usuario forzó el cierre de la app; para ese caso la red de
 * seguridad vive del lado de la app, en `PendingSolicitudesController`, que
 * cancela la notificación cuando la solicitud desaparece de su lista.
 */
alCambiarSolicitud(
  "onSolicitudDejaDeBuscar",
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();
    if (!before || !after) return null;

    // Volver a repartir: un viaje programado que se activó o un cambio de
    // vehículo a mitad de búsqueda (los conductores del tipo nuevo nunca
    // recibieron el aviso).
    if (
      debeRepartirDeNuevo(
        normalizeEstado(before.estado || before.status || ""),
        normalizeEstado(after.estado || after.status || ""),
        before,
        after
      )
    ) {
      // Para los administradores solo es nueva si era un viaje programado.
      const programada = !ESTADOS_BUSCANDO.includes(normalizeEstado(before.estado || before.status || ""));
      await Promise.all([
        repartirSolicitud(event, after, "repartirDeNuevo"),
        programada ? avisarSolicitudNueva(event, after) : null,
      ]);
      return null;
    }

    const norm = (d) => (d.estado || d.status || "").toString().toLowerCase().trim();
    const estabaBuscando = ESTADOS_BUSCANDO.includes(norm(before));
    const sigueBuscando = ESTADOS_BUSCANDO.includes(norm(after));
    if (!estabaBuscando || sigueBuscando) return null;

    const db = getFirestore();
    const refNotificados = db
      .collection(COLECCION_NOTIFICADOS)
      .doc(event.params.solicitudId);

    let registro = null;
    try {
      const snap = await refNotificados.get();
      registro = snap.exists ? snap.data() : null;
    } catch (err) {
      console.error(`Error leyendo destinatarios: ${err.message}`);
      return null;
    }
    if (!registro) return null;

    const notificados = Array.isArray(registro.uids) ? registro.uids : [];
    if (notificados.length === 0) return null;

    // El conductor asignado sí quiere saber del viaje: su aviso se lo manda
    // `onSolicitudEstadoChangeConductor`, no hay que borrarle nada.
    const asignado = extractConductorId(after);
    const aRetirar = notificados.filter((uid) => uid && uid !== asignado);

    // La clave guardada, no una recalculada: recomponerla acá con otros datos
    // daría un id distinto al que se usó para mostrarla y el retiro no
    // borraría nada.
    const clave = registro.notifClave;
    if (!clave || aRetirar.length === 0) {
      await refNotificados.delete().catch(() => null);
      return null;
    }

    let tokens = [];
    try {
      const docs = await db.getAll(
        ...aRetirar.map((uid) => db.collection("usuarios").doc(uid))
      );
      tokens = docs
        .map((d) => (d.exists ? d.data().fcmToken : null))
        .filter((t) => typeof t === "string" && t.length > 0);
    } catch (err) {
      console.error(`Error leyendo tokens para retiro: ${err.message}`);
      return null;
    }

    if (tokens.length === 0) {
      await refNotificados.delete().catch(() => null);
      return null;
    }

    try {
      if (!(await unaVez(event, "onSolicitudDejaDeBuscar"))) return null;
      const resp = await getMessaging().sendEachForMulticast(
        buildRetiroMessage({
          tokens,
          clave,
          extraData: {
            solicitudId: event.params.solicitudId,
            clienteId: registro.clienteId || "",
          },
        })
      );
      console.log(
        `🧹 Retiro de "Solicitud entrante": ${resp.successCount}/${tokens.length} conductores.`
      );
    } catch (err) {
      console.error(`❌ Error enviando retiro de notificación: ${err.message}`);
    }

    await refNotificados.delete().catch(() => null);
    return null;
  }
);

/**
 * Cloud Function: Notifica al cliente por push cuando el conductor está por
 * llegar al punto de recogida, mientras la solicitud está en estado
 * "asignado" (tramo en el que el conductor se dirige hacia el cliente).
 * Dispara si se cumple CUALQUIERA de los dos criterios (no ambos):
 * <= [PROXIMIDAD_DISTANCIA_METROS] en línea recta, o <=
 * [PROXIMIDAD_ETA_MINUTOS] minutos estimados a esa distancia. Complementa el
 * aviso local de TripTrackingViewModel, que solo funciona con la app del
 * cliente abierta y en esa pantalla.
 */
// Umbral de distancia en línea recta para avisar "tu conductor está cerca".
const PROXIMIDAD_DISTANCIA_METROS = 80;

// Segundo criterio, independiente del anterior: si va a llegar en <= 5 min
// aunque todavía esté a más de `PROXIMIDAD_DISTANCIA_METROS` (por ejemplo,
// viene por una avenida rápida). Sin ruteo real (evitaría llamar a la
// Directions API en cada actualización de GPS del conductor, que llega cada
// ~15m mientras dura el viaje), el ETA es una estimación por velocidad
// promedio: puede avisar algo antes o después del minuto real si hay tráfico
// o el conductor tiene que rodear una manzana.
const PROXIMIDAD_ETA_MINUTOS = 5;

alCambiarSolicitud(
  "onConductorProximidadCliente",
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();
    if (!before || !after) return null;

    if (after.proximidadNotificada === true) return null;

    const estado = (after.estado || after.status || "").toString().toLowerCase().trim();
    if (estado !== "asignado") return null;

    const conductorPos = extractConductorPoint(after);
    const pickup = extractPickupPoint(after);
    if (!conductorPos || !pickup) return null;

    const distancia = haversineMeters(
      conductorPos.lat,
      conductorPos.lng,
      pickup.lat,
      pickup.lng
    );
    const etaMinutosEstimado = distancia / VELOCIDAD_M_POR_MIN;
    const estaCerca = distancia <= PROXIMIDAD_DISTANCIA_METROS;
    const estaPorLlegar = etaMinutosEstimado <= PROXIMIDAD_ETA_MINUTOS;
    if (!estaCerca && !estaPorLlegar) return null;

    const clienteId = extractClienteId(after);
    if (!clienteId) return null;

    // Reclamar el aviso ANTES de enviarlo, en una transacción.
    //
    // El chequeo de `after.proximidadNotificada` de arriba no alcanza: esta
    // función se dispara con CADA update del documento y el conductor escribe
    // su GPS seguido, así que dos updates casi simultáneos producían dos
    // invocaciones concurrentes que leían el flag en `false` y ambas enviaban
    // la push — el cliente recibía "Tu conductor está cerca" dos veces (visto
    // en dispositivo real). Marcar el flag después del envío deja abierta toda
    // la ventana del `send()`.
    //
    // Con la transacción solo una invocación logra pasar de `false` a `true`;
    // las demás salen sin notificar.
    const dbProximidad = getFirestore();
    const solicitudRef = dbProximidad
      .collection("solicitudes")
      .doc(event.params.solicitudId);
    try {
      const reclamado = await dbProximidad.runTransaction(async (tx) => {
        const snap = await tx.get(solicitudRef);
        if (!snap.exists) return false;
        if (snap.data().proximidadNotificada === true) return false;
        tx.update(solicitudRef, { proximidadNotificada: true });
        return true;
      });
      if (!reclamado) return null;
    } catch (err) {
      console.error(`❌ Error reclamando aviso de proximidad: ${err.message}`);
      return null;
    }

    const db = getFirestore();
    const fcmToken = await getClienteFcmToken(db, clienteId);
    if (!fcmToken) {
      console.log(`No se encontró token FCM para el cliente: ${clienteId}`);
      return null;
    }

    const title = "🚗 Tu conductor está cerca";
    const body = "El conductor está por llegar. ¡Prepárate para abordar!";

    const message = buildFcmMessage({
      token: fcmToken,
      title,
      body,
      type: "conductor_cerca",
      entidad: event.params.solicitudId,
      extraData: { solicitudId: event.params.solicitudId },
    });

    try {
      await getMessaging().send(message);
      console.log(`✅ Notif. proximidad enviada al cliente ${clienteId}`);
    } catch (err) {
      // El flag ya quedó reclamado arriba: si el envío falla no se reintenta.
      // Es deliberado — un aviso de proximidad perdido es preferible a
      // arriesgar el duplicado, y el cliente ve al conductor acercarse en el
      // mapa de todas formas.
      console.error(`❌ Error enviando notif. de proximidad: ${err.message}`);
    }

    return null;
  }
);

// Último envío de la llegada en vivo por solicitud; solo lo usa el servidor
// (sin regla en firestore.rules: cerrado a la app).
const COLECCION_LLEGADAS = "llegadas_en_vivo";

/**
 * Cloud Function: llegada del conductor en vivo en la pantalla de bloqueo del
 * cliente (Android). Mientras llega ("asignado"), un push cada 30 s o 100 m;
 * al llegar, "Tu conductor llegó" con el código; en ruta, cuánto falta para el
 * destino cada minuto; al terminar, cancelar o quedar sin respuesta, la quita. Ver `llegada_en_vivo.js`.
 */
alCambiarSolicitud(
  "onLlegadaEnVivo",
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();
    if (!before || !after) return null;

    const estadoDe = (d) => normalizeEstado(d.estado || d.status);
    const antes = etapaEnVivo(estadoDe(before));
    const ahora = etapaEnVivo(estadoDe(after));
    // Nunca estuvo asignado: nada que mostrar ni quitar.
    if (antes === "fin" && ahora === "fin") return null;
    const codigoDe = (d) => (d.verificacion && d.verificacion.codigo) || null;
    // Un viaje sin coordenadas de destino no tiene qué medir: se quita al subir.
    const destino = extractLatLng(after.destino);
    if (antes === "viajando" && ahora === "viajando" && !destino) return null;
    // Ya llegó: solo se reenvía si aparece el código.
    if (antes === "llego" && ahora === "llego" && codigoDe(before) === codigoDe(after)) {
      return null;
    }

    const clienteId = extractClienteId(after);
    if (!clienteId) return null;
    const solicitudId = event.params.solicitudId;
    const db = getFirestore();
    const ref = db.collection(COLECCION_LLEGADAS).doc(solicitudId);
    const c = after.conductor || {};
    const conductor = {
      nombre: c.nombre,
      placa: c.placa,
      modelo: c.modeloVehiculo,
      color: c.colorVehiculo,
    };

    let contenido = null;
    const pickup = extractPickupPoint(after);
    if (ahora === "llegando" || (ahora === "viajando" && destino)) {
      const meta = ahora === "llegando" ? pickup : destino;
      // Al subir está en la recogida; la copia de la solicitud es de antes.
      const pos = (ahora === "viajando" && antes !== ahora && pickup) || extractConductorPoint(after);
      if (!pos || !meta) return null;
      // Chat, avisos y tokens también tocan la solicitud: sin GPS nuevo no hay
      // nada que medir y se ahorra la lectura de la transacción.
      const posAntes = antes === ahora ? extractConductorPoint(before) : null;
      if (posAntes && posAntes.lat === pos.lat && posAntes.lng === pos.lng) return null;
      const distancia = haversineMeters(pos.lat, pos.lng, meta.lat, meta.lng);
      const ms = Date.now();
      // En transacción: el GPS llega seguido y dos invocaciones a la vez
      // enviarían dos (mismo problema que el aviso de proximidad).
      let inicial;
      try {
        inicial = await db.runTransaction(async (tx) => {
          const [snap, viaje] = await tx.getAll(ref, db.collection("solicitudes").doc(solicitudId));
          // Ya cambió de etapa: enviarla ahora dejaría el aviso pegado después
          // de haberlo quitado.
          if (etapaEnVivo(estadoDe(viaje.data() || {})) !== ahora) return null;
          // Lo de la recogida no cuenta para el tramo al destino.
          const guardado = snap.exists ? snap.data() : null;
          const previo = guardado && (guardado.etapa || "llegando") === ahora ? guardado : null;
          const movido = previo
            ? haversineMeters(previo.lat, previo.lng, pos.lat, pos.lng)
            : null;
          if (!debeActualizarEnVivo(previo, ms, movido, ahora)) return null;
          const distanciaInicial =
            previo && typeof previo.distanciaInicial === "number"
              ? previo.distanciaInicial
              : ahora === "viajando" && pickup
                ? haversineMeters(pickup.lat, pickup.lng, meta.lat, meta.lng)
                : distancia;
          tx.set(ref, { etapa: ahora, at: ms, lat: pos.lat, lng: pos.lng, distanciaInicial });
          return distanciaInicial;
        });
      } catch (err) {
        console.error(`❌ Llegada en vivo: no se pudo reclamar el envío: ${err.message}`);
        return null;
      }
      if (inicial == null) return null;
      contenido = contenidoEnVivo({
        etapa: ahora,
        distancia,
        distanciaInicial: inicial,
        conductor,
        destino: after.destino && (after.destino.direccion || after.destino.title || after.destino.address),
      });
    } else if (ahora === "llego") {
      const v = after.verificacion || {};
      contenido = contenidoEnVivo({
        etapa: "llego",
        conductor,
        codigo: v.validadoEn ? null : v.codigo,
      });
    } else {
      await ref.delete().catch(() => null);
    }

    const token = await getClienteFcmToken(db, clienteId);
    if (!token) return null;
    // iPhone con Live Activity: se actualiza ella; si no, la notificación de
    // Android (un iPhone sin el token la ignora).
    const liveToken = (after.cliente && after.cliente.liveActivityToken) || null;
    const message = liveToken
      ? mensajeIosEnVivo(token, liveToken, contenido, Date.now())
      : mensajeEnVivo(token, solicitudId, contenido);
    try {
      await getMessaging().send(message);
    } catch (err) {
      // Sin reintento: la siguiente actualización la reemplaza.
      console.error(`❌ Llegada en vivo: error enviando: ${err.message}`);
    }
    return null;
  }
);

/**
 * Extrae del mapa `contraofertas` de una solicitud las entradas en estado
 * "pendiente_cliente", indexadas por clave `conductorId:valorRedondeado`
 * (mismo criterio de deduplicación que usa BuscandoTaxiViewModel del lado
 * del cliente): un mismo conductor con un valor distinto cuenta como una
 * contraoferta nueva.
 */
function extractPendingContraofertas(data) {
  const map = data && data.contraofertas;
  const result = new Map();
  if (!map || typeof map !== "object") return result;

  for (const [key, raw] of Object.entries(map)) {
    if (!raw || typeof raw !== "object") continue;
    if (raw.estado !== "pendiente_cliente") continue;
    const valor = typeof raw.valor === "number" ? raw.valor : null;
    if (valor == null) continue;
    const conductorId =
      (raw.conductor && (raw.conductor.id || raw.conductor.uid)) ||
      raw.conductorId ||
      key;
    const nombre =
      (raw.conductor && raw.conductor.nombre) || raw.conductorNombre || "Un conductor";
    result.set(`${conductorId}:${Math.round(valor)}`, { valor, nombre });
  }
  return result;
}

/**
 * Cloud Function: notifica al cliente por push cuando un conductor envía o
 * actualiza una contraoferta ("pendiente_cliente"). Antes esto solo se
 * mostraba con una notificación local
 * (BuscandoTaxiViewModel._mostrarNotificacionContraoferta), que no llega si
 * el cliente tiene la app en background/cerrada mientras espera.
 */
alCambiarSolicitud(
  "onContraofertaCreada",
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();
    if (!before || !after) return null;

    const beforeOfertas = extractPendingContraofertas(before);
    const afterOfertas = extractPendingContraofertas(after);

    // Compat: formato legacy de contraoferta única (sin mapa `contraofertas`).
    const beforeLegacy = before.contraoferta;
    const afterLegacy = after.contraoferta;
    const legacyEsNueva =
      afterLegacy &&
      afterLegacy.estado === "pendiente_cliente" &&
      typeof afterLegacy.valor === "number" &&
      !(
        beforeLegacy &&
        beforeLegacy.estado === "pendiente_cliente" &&
        beforeLegacy.valor === afterLegacy.valor
      );

    const nuevas = [...afterOfertas.keys()].filter(
      (key) => !beforeOfertas.has(key)
    );

    if (nuevas.length === 0 && !legacyEsNueva) return null;

    const clienteId = extractClienteId(after);
    if (!clienteId) return null;

    const db = getFirestore();
    const fcmToken = await getClienteFcmToken(db, clienteId);
    if (!fcmToken) {
      console.log(`No se encontró token FCM para el cliente: ${clienteId}`);
      return null;
    }

    // Notificar la contraoferta más barata entre las nuevas (mismo orden que
    // la lista que ve el cliente en su app).
    let valor = legacyEsNueva ? afterLegacy.valor : null;
    if (nuevas.length > 0) {
      const valores = nuevas.map((key) => afterOfertas.get(key).valor);
      const minNueva = Math.min(...valores);
      valor = valor == null ? minNueva : Math.min(valor, minNueva);
    }

    const valorTexto = Math.round(valor).toLocaleString("es-CO");
    const title = "💬 Contraoferta del conductor";
    const body = `Te proponen un nuevo valor: $${valorTexto}`;

    const message = buildFcmMessage({
      token: fcmToken,
      title,
      body,
      type: "contraoferta",
      entidad: event.params.solicitudId,
      extraData: { solicitudId: event.params.solicitudId },
    });

    try {
      if (!(await unaVez(event, "onContraofertaCreada"))) return null;
      await getMessaging().send(message);
      console.log(`✅ Notif. contraoferta enviada al cliente ${clienteId}`);
    } catch (err) {
      console.error(`❌ Error enviando notif. de contraoferta: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: Notifica por push al destinatario de un mensaje de chat de
 * viaje (cliente ↔ conductor). Antes esto solo se mostraba con
 * flutter_local_notifications mientras la pantalla de chat/tracking del
 * destinatario seguía montada — con la app en background o cerrada, el
 * mensaje no se enteraba.
 */
exports.onTripChatMessageCreated = onDocumentCreated(
  {
    document: "solicitudes/{solicitudId}/mensajes/{mensajeId}",
    region: "us-central1",
  },
  async (event) => {
    const msg = event.data.data();
    if (!msg) return null;

    const senderId = msg.senderId;
    const texto = (msg.texto || msg.text || "").toString().trim();
    if (!senderId || !texto) return null;

    const db = getFirestore();
    const tripSnap = await db
      .collection("solicitudes")
      .doc(event.params.solicitudId)
      .get();
    if (!tripSnap.exists) return null;
    const trip = tripSnap.data();

    const clienteId = extractClienteId(trip);
    const conductorId = extractConductorId(trip);

    let recipientToken = null;
    let recipientLabel = "";
    if (senderId === clienteId && conductorId) {
      recipientToken = await getConductorFcmToken(db, conductorId);
      recipientLabel = "conductor";
    } else if (senderId === conductorId && clienteId) {
      recipientToken = await getClienteFcmToken(db, clienteId);
      recipientLabel = "cliente";
    } else {
      return null;
    }

    if (!recipientToken) {
      console.log(`Sin token FCM para notificar chat al ${recipientLabel}.`);
      return null;
    }

    // El nombre del conductor estaba hardcodeado como "Conductor": el cliente
    // recibía "💬 Conductor" en vez del nombre real, aunque el documento lo
    // trae denormalizado en `conductor.nombre` (lo escribe
    // `_buildConductorPayload` al aceptar). El lado contrario sí usaba el
    // nombre del cliente.
    const senderName =
      recipientLabel === "conductor"
        ? trip.cliente?.nombre || "Cliente"
        : trip.conductor?.nombre || "Conductor";

    const message = buildFcmMessage({
      token: recipientToken,
      title: `💬 ${senderName}`,
      body: texto,
      type: "trip_chat_message",
      // Por conversación: varios mensajes seguidos dejan UN aviso, no N.
      entidad: event.params.solicitudId,
      extraData: { solicitudId: event.params.solicitudId },
    });

    try {
      if (!(await unaVez(event, "onTripChatMessageCreated"))) return null;
      await getMessaging().send(message);
      console.log(`✅ Notif. chat de viaje enviada al ${recipientLabel}.`);
    } catch (err) {
      console.error(`❌ Error enviando notif. de chat: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: Notifica por push al usuario (cliente o conductor) cuando
 * el admin responde en el chat de soporte. El sentido usuario→admin ya viaja
 * por push (SoporteChatService llama a AdminFcmService directamente desde la
 * app); a este le faltaba el equivalente en el sentido admin→usuario.
 */
exports.onSoporteChatMensajeCreado = onDocumentCreated(
  {
    document: "soporte_chats/{userId}/mensajes/{mensajeId}",
    region: "us-central1",
  },
  async (event) => {
    const msg = event.data.data();
    if (!msg || msg.esAdmin !== true) return null;

    const texto = (msg.texto || "").toString().trim();
    if (!texto) return null;

    const db = getFirestore();
    const userId = event.params.userId;
    let fcmToken = null;
    try {
      const userDoc = await db.collection("usuarios").doc(userId).get();
      if (userDoc.exists) fcmToken = userDoc.data().fcmToken;
    } catch (err) {
      console.error("Error buscando token de usuario para soporte:", err);
    }
    if (!fcmToken) return null;

    const message = buildFcmMessage({
      token: fcmToken,
      title: "🛟 Soporte — Respuesta recibida",
      body: texto,
      // OJO: distinto de "soporte_chat" (ese type es para el push
      // usuario→admin y fcm_service.dart lo navega a AdminHubScreen). Este es
      // el sentido admin→usuario; un cliente/conductor no debe abrir esa
      // pantalla de admin al tocar la notificación.
      type: "soporte_chat_respuesta",
      entidad: userId,
      extraData: { userId },
    });

    try {
      if (!(await unaVez(event, "onSoporteChatMensajeCreado"))) return null;
      await getMessaging().send(message);
      console.log(`✅ Notif. respuesta de soporte enviada a ${userId}.`);
    } catch (err) {
      console.error(`❌ Error enviando notif. de soporte: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: Notifica por push a TODOS los administradores cuando un
 * cliente activa el botón de pánico. Antes solo existía un listener local
 * (SoporteNotificationService.iniciarEscuchaEmergencias) que requería la app
 * del admin abierta — inaceptable para un evento de seguridad crítico.
 */
exports.onEmergenciaCreada = onDocumentCreated(
  {
    document: "emergencias/{emergenciaId}",
    region: "us-central1",
  },
  async (event) => {
    const data = event.data.data();
    if (!data) return null;

    const db = getFirestore();
    const tokens = await getAdminTokens(db);
    if (tokens.length === 0) return null;

    const motivos = Array.isArray(data.motivos) ? data.motivos.join(", ") : "";
    const body = motivos || "Un cliente activó el botón de pánico.";

    const message = buildFcmMessage({
      tokens,
      title: "🚨 EMERGENCIA — cliente en peligro",
      body,
      type: "emergencia",
      // Por documento: dos emergencias distintas deben convivir en la bandeja.
      entidad: event.params.emergenciaId,
      extraData: { emergenciaId: event.params.emergenciaId },
      channelId: "taxi_emergencia_channel",
    });
    // Urgencia máxima: una emergencia no debe sonar como una notificación
    // normal (el canal ya lo fija `buildFcmMessage`).
    message.apns.headers["apns-priority"] = "10";

    try {
      if (!(await unaVez(event, "onEmergenciaCreada"))) return null;
      const resp = await getMessaging().sendEachForMulticast(message);
      console.log(
        `✅ Notif. emergencia: ${resp.successCount}/${tokens.length} admins notificados.`
      );
    } catch (err) {
      console.error(`❌ Error enviando notif. de emergencia: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: Notifica por push a TODOS los administradores cuando un
 * usuario (cliente o conductor, nunca un admin) manda un mensaje en el chat
 * de soporte. Reemplaza a `AdminFcmService.sendToAllAdmins`, que hacía esto
 * mismo desde el cliente con la server key legacy de FCM repartida a todos
 * los dispositivos vía Remote Config (auditoría de seguridad — esa key es
 * de proyecto, no de usuario, y el endpoint Legacy HTTP que usaba ya está
 * desmantelado por Google, así que ese envío tampoco funcionaba).
 * Complementa a `onSoporteChatMensajeCreado` (sentido admin→usuario).
 */
exports.onSoporteChatMensajeUsuarioCreado = onDocumentCreated(
  {
    document: "soporte_chats/{userId}/mensajes/{mensajeId}",
    region: "us-central1",
  },
  async (event) => {
    const msg = event.data.data();
    if (!msg || msg.esAdmin === true) return null;

    const texto = (msg.texto || "").toString().trim();
    if (!texto) return null;

    const db = getFirestore();
    const tokens = await getAdminTokens(db);
    if (tokens.length === 0) return null;

    let userName = "Usuario";
    try {
      const userDoc = await db.collection("usuarios").doc(event.params.userId).get();
      if (userDoc.exists) {
        userName = (userDoc.data().nombre || userName).toString();
      }
    } catch (err) {
      console.error("Error buscando nombre de usuario para soporte:", err);
    }

    const message = buildFcmMessage({
      tokens,
      title: `Soporte — ${userName}`,
      body: texto,
      type: "soporte_chat",
      entidad: event.params.userId,
      extraData: { userId: event.params.userId },
    });

    try {
      if (!(await unaVez(event, "onSoporteChatMensajeUsuarioCreado"))) return null;
      const resp = await getMessaging().sendEachForMulticast(message);
      console.log(
        `✅ Notif. soporte (usuario→admin): ${resp.successCount}/${tokens.length} admins notificados.`
      );
    } catch (err) {
      console.error(`❌ Error enviando notif. de soporte: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: Notifica por push a TODOS los administradores cuando un
 * conductor manda su solicitud de activación (registro nuevo o "Conectado"
 * con membresía no activa). Reemplaza a las dos llamadas a
 * `AdminFcmService.sendToAllAdmins` en
 * `completar_registro_conductor_view.dart` y `activacion_servicio_view.dart`
 * — mismo motivo que el trigger de soporte de arriba. Dispara con
 * `onDocumentWritten` (no `onDocumentUpdated`) porque
 * `UserDataService.guardarSolicitudConductor` puede ser la escritura que crea
 * el campo en el doc.
 */
exports.onSolicitudActivacionConductor = onDocumentWritten(
  {
    document: "usuarios/{uid}",
    region: "us-central1",
  },
  async (event) => {
    const before = event.data.before.exists ? event.data.before.data() : null;
    const after = event.data.after.exists ? event.data.after.data() : null;
    if (!after) return null;

    // D3: el registro avisa "Nuevo conductor por validar"; el comprobante de
    // la membresía solo antes del fin de la membresía (RF-57, D-10b). La
    // configuración se lee solo si hay comprobante nuevo.
    const db = getFirestore();
    const modo = { config: null, uid: event.params.uid, ahora: Date.now() };
    if (enviaComprobante(before, after)) modo.config = await leerConfigComision(db);
    const aviso = avisoActivacionConductor(before, after, modo);
    if (!aviso) return null;

    const tokens = await getAdminTokens(db);
    if (tokens.length === 0) return null;

    const message = buildFcmMessage({
      tokens,
      ...aviso,
      type: "solicitud_conductor",
      entidad: event.params.uid,
      extraData: { uid: event.params.uid },
    });

    try {
      if (!(await unaVez(event, "onSolicitudActivacionConductor"))) return null;
      const resp = await getMessaging().sendEachForMulticast(message);
      console.log(
        `✅ Notif. solicitud de activación: ${resp.successCount}/${tokens.length} admins notificados.`
      );
    } catch (err) {
      console.error(`❌ Error enviando notif. de activación: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: notifica por push a todos los administradores cuando se
 * registra un cliente nuevo. Dispara con `onDocumentCreated` (la primera
 * escritura del doc `usuarios/{uid}`) filtrando por `rol: 'cliente'` — el
 * alta de un conductor la crea un admin a mano desde el panel y no debe
 * generar esta notificación.
 */
// Avisa cuando el cliente TERMINA su registro (perfil completo con foto),
// no cuando se crea la cuenta: una cuenta a medias no se lista en el panel.
// `onDocumentWritten` porque esa es una actualización del doc, que además
// puede haber nacido solo con el `fcmToken`. Ver
// `esRegistroDeClienteCompletado`.
exports.onNuevoClienteRegistrado = onDocumentWritten(
  {
    document: "usuarios/{uid}",
    region: "us-central1",
  },
  async (event) => {
    const before = event.data.before.exists ? event.data.before.data() : null;
    const after = event.data.after.exists ? event.data.after.data() : null;
    if (!esRegistroDeClienteCompletado(before, after)) return null;

    const db = getFirestore();
    const tokens = await getAdminTokens(db);
    if (tokens.length === 0) return null;

    const nombre =
      [after.nombre, after.apellido]
        .filter((p) => p && String(p).trim())
        .join(" ")
        .trim() || "Un nuevo cliente";

    const message = buildFcmMessage({
      tokens,
      title: "Nuevo cliente registrado",
      body: `${nombre} se registró en la app.`,
      type: "nuevo_cliente",
      entidad: event.params.uid,
      extraData: { uid: event.params.uid },
    });

    try {
      if (!(await unaVez(event, "onNuevoClienteRegistrado"))) return null;
      const resp = await getMessaging().sendEachForMulticast(message);
      console.log(
        `✅ Notif. nuevo cliente: ${resp.successCount}/${tokens.length} admins notificados.`
      );
    } catch (err) {
      console.error(`❌ Error enviando notif. de nuevo cliente: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: notifica al conductor cuando un admin le aprueba la
 * membresía. Reemplaza a `UserDataService.aprobarMembresiaConductor`
 * mandando el `fcmToken` recibido por parámetro a
 * `AdminFcmService.sendToToken` — mismo motivo que los dos triggers de
 * arriba. El token ya vive en el propio doc (`FcmService._persistToken`),
 * así que no hace falta que el cliente lo pase.
 */
exports.onMembresiaActivada = onDocumentWritten(
  {
    document: "usuarios/{uid}",
    region: "us-central1",
  },
  async (event) => {
    const before = event.data.before.exists ? event.data.before.data() : null;
    const after = event.data.after.exists ? event.data.after.data() : null;
    if (!after) return null;

    const yaActiva = before ? before.membresia === "activa" : false;
    if (yaActiva || after.membresia !== "activa" || !after.fcmToken) return null;
    // Desde el fin de la membresía (RF-57, D-10b): una versión vieja que
    // escriba `membresia: 'activa'` no dispara el aviso.
    const config = await leerConfigComision(getFirestore());
    if (!avisaMembresiaActivada(before, after, { config, uid: event.params.uid, ahora: Date.now() })) return null;
    const fcmToken = after.fcmToken;

    const nombre = (after.nombre || "Conductor").toString();
    const dias = after.membresiaDias;
    const body = dias
      ? `Hola ${nombre}, tu membresía de conductor ya está activa por ${dias} días.`
      : `Hola ${nombre}, tu membresía de conductor ya está activa.`;

    const message = buildFcmMessage({
      token: fcmToken,
      title: "¡Membresía activada!",
      body,
      type: "membresia_activada",
      entidad: event.params.uid,
    });

    try {
      if (!(await unaVez(event, "onMembresiaActivada"))) return null;
      await getMessaging().send(message);
      console.log(`✅ Notif. membresía activada enviada a ${event.params.uid}.`);
    } catch (err) {
      console.error(`❌ Error enviando notif. de membresía: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: acumula los promedios de calificación de un viaje:
 * - del conductor en `usuarios/{conductorId}` cuando el cliente califica
 *   (`calificacion`);
 * - del cliente en `calificaciones_clientes/{clienteId}` cuando el conductor
 *   lo califica (`calificacionCliente`).
 * Un mismo disparador para las dos, para no sumar invocaciones por cada
 * escritura a `solicitudes`.
 *
 * Antes esto lo escribía el propio cliente desde la app (transacción sobre
 * `usuarios/{conductorId}`), pero `firestore.rules` solo permite `update` en
 * `usuarios/{uid}` al dueño del doc o a un admin — un cliente nunca puede
 * escribir el doc de otro usuario. Fallaba en silencio (permission-denied
 * atrapado en try/catch, solo logueado a Crashlytics): la calificación
 * individual sí quedaba en `solicitudes/{id}.calificacion`, pero el promedio
 * agregado nunca se actualizaba (hallazgo QA en dispositivo real,
 * 2026-09-05). Con Admin SDK del lado servidor no aplican las reglas de
 * cliente, así que esta es la única escritura legítima a ese agregado.
 */
alCambiarSolicitud(
  "onCalificacionRegistrada",
  async (event) => {
    const beforeData = event.data.before.data();
    const afterData = event.data.after.data();
    if (!beforeData || !afterData || !esCalificable(beforeData)) return null;

    const db = getFirestore();
    const solicitudId = event.params.solicitudId;

    // Cliente → conductor: promedio en `usuarios/{conductorId}` (los campos
    // que ya leía la app).
    const alConductor = calificacionNueva(beforeData, afterData, "calificacion");
    const conductorId = extractConductorId(afterData);
    if (
      alConductor != null &&
      conductorId &&
      (await unaVez(event, "onCalificacionRegistrada:conductor"))
    ) {
      await acumularEn(
        db,
        db.collection("usuarios").doc(conductorId),
        alConductor,
        (d) => ({
          promedio: Number(
            d.calificacionConductor ??
              d.calificacionPromedio ??
              d.calificacion ??
              d.rating ??
              0
          ),
          total: Number(d.totalCalificaciones ?? d.totalRatings ?? 0),
        }),
        ({ promedio, total }) => ({
          calificacionConductor: promedio,
          calificacionPromedio: promedio,
          totalCalificaciones: total,
        }),
        `conductor ${conductorId} (solicitud ${solicitudId})`
      );
    }

    // Conductor → cliente: promedio en `calificaciones_clientes/{clienteId}`
    // (colección aparte: un conductor no puede leer el `usuarios` de otro,
    // y así el cliente no puede editar su propio promedio).
    const alCliente = calificacionNueva(
      beforeData,
      afterData,
      "calificacionCliente"
    );
    const clienteId = afterData.cliente && afterData.cliente.id;
    if (
      alCliente != null &&
      clienteId &&
      (await unaVez(event, "onCalificacionRegistrada:cliente"))
    ) {
      await acumularEn(
        db,
        db.collection("calificaciones_clientes").doc(clienteId),
        alCliente,
        (d) => ({ promedio: Number(d.promedio), total: Number(d.total) }),
        ({ promedio, total }) => ({
          promedio,
          total,
          updatedAt: FieldValue.serverTimestamp(),
        }),
        `cliente ${clienteId} (solicitud ${solicitudId})`
      );
    }

    return null;
  }
);

/** Suma [puntaje] al promedio guardado en [ref], en una transacción. */
async function acumularEn(db, ref, puntaje, leer, escribir, etiqueta) {
  try {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      const previo = leer(snap.exists ? snap.data() : {});
      tx.set(ref, escribir(acumular(previo.promedio, previo.total, puntaje)), {
        merge: true,
      });
    });
    console.log(`✅ Calificación acumulada para ${etiqueta}.`);
  } catch (err) {
    console.error(`❌ Error acumulando calificación de ${etiqueta}: ${err.message}`);
  }
}

/**
 * Cloud Function: Notifica por push a TODOS los administradores cuando se
 * crea un reporte sobre un conductor (problema reportado por el cliente).
 */
exports.onReporteCreado = onDocumentCreated(
  {
    document: "reportes/{reporteId}",
    region: "us-central1",
  },
  async (event) => {
    const data = event.data.data();
    if (!data) return null;

    const db = getFirestore();
    const tokens = await getAdminTokens(db);
    if (tokens.length === 0) return null;

    const conductor = (data.conductor || "conductor").toString();
    const motivos = Array.isArray(data.motivos) ? data.motivos.join(", ") : "";
    const body = motivos || "Reporte enviado por un cliente.";

    const message = buildFcmMessage({
      tokens,
      title: `⚠️ Nuevo reporte — ${conductor}`,
      body,
      type: "reporte",
      entidad: event.params.reporteId,
      extraData: { reporteId: event.params.reporteId },
    });

    try {
      if (!(await unaVez(event, "onReporteCreado"))) return null;
      const resp = await getMessaging().sendEachForMulticast(message);
      console.log(
        `✅ Notif. reporte: ${resp.successCount}/${tokens.length} admins notificados.`
      );
    } catch (err) {
      console.error(`❌ Error enviando notif. de reporte: ${err.message}`);
    }

    return null;
  }
);

/**
 * Cloud Function: Notifica por push a TODOS los administradores cuando un
 * cliente o conductor envía una sugerencia.
 */
exports.onSugerenciaCreada = onDocumentCreated(
  {
    document: "sugerencias/{sugerenciaId}",
    region: "us-central1",
  },
  async (event) => {
    const data = event.data.data();
    if (!data) return null;

    const db = getFirestore();
    const tokens = await getAdminTokens(db);
    if (tokens.length === 0) return null;

    const tipo = (data.tipo || "usuario").toString();
    const mensaje = (data.mensaje || "").toString().trim();

    const message = buildFcmMessage({
      tokens,
      title: `💡 Nueva sugerencia — ${tipo}`,
      body: mensaje || "Un usuario envió una sugerencia.",
      type: "sugerencia",
      entidad: event.params.sugerenciaId,
      extraData: { sugerenciaId: event.params.sugerenciaId },
    });

    try {
      if (!(await unaVez(event, "onSugerenciaCreada"))) return null;
      const resp = await getMessaging().sendEachForMulticast(message);
      console.log(
        `✅ Notif. sugerencia: ${resp.successCount}/${tokens.length} admins notificados.`
      );
    } catch (err) {
      console.error(`❌ Error enviando notif. de sugerencia: ${err.message}`);
    }

    return null;
  }
);

// `debugPush` (función de diagnóstico que enviaba una push a un token
// arbitrario) se eliminó: era un `onRequest` sin verificación de auth ni App
// Check, así que cualquiera con la URL podía mandar notificaciones a cualquier
// token FCM suplantando a la app. Para probar pushes, usar la consola de
// Firebase Cloud Messaging (permite enviar a un token concreto) en vez de
// exponer un endpoint público.

/**
 * Cloud Function programada: cancela automáticamente solicitudes que llevan
 * demasiado tiempo en estado 'buscando' sin que ningún conductor las tome.
 *
 * Necesaria porque la cancelación por inactividad del lado del cliente (ver
 * buscando_taxi_view.dart) es un Timer en memoria de la app: si el usuario
 * mata la app desde el selector de apps recientes de Android antes de que
 * ese timer corra, el proceso Dart muere con él y nadie cancela la
 * solicitud — queda huérfana en Firestore hasta que el cliente reabra la
 * app (y auth_service.dart la cancele al detectarla). Este barrido corre
 * server-side sin depender en absoluto de que la app vuelva a abrirse.
 */
// 15 min desde `createdAt` sin conductor. Antes eran 3, y con ese valor este
// barrido dejaba de ser la red de seguridad que describe el comentario de
// arriba para pasar a ser QUIEN decidía el final de toda búsqueda: ninguna
// solicitud llegaba viva ni a los 5 minutos, con el cliente mirando la
// pantalla.
//
// Con el cliente presente decide la app: `BuscandoTaxiViewModel` le propone
// cambiar la oferta cada 5 min y cancela sola si deja una propuesta sin
// responder 5 min — o sea que una búsqueda abandonada muere a los 10 min,
// bastante antes que este barrido.
//
// LÍMITE CONOCIDO: la query filtra por `createdAt`, no por actividad, así que
// un cliente que conteste cada 5 min igual pierde la búsqueda a los 15. Para
// que responder la mantenga viva de verdad habría que filtrar por `updatedAt`
// (y tocarlo en cada respuesta del cliente), lo que pide un índice compuesto
// nuevo `estado + updatedAt`.
// Retención de las solicitudes canceladas antes de borrarlas. La base guarda
// solo activas y terminadas; las canceladas se purgan, pero no al instante:
// 30 min evitan cualquier carrera con un conductor que estuviera aceptando en
// ese mismo momento. Bajó de 24 h a 30 min a pedido del negocio (oct 2026):
// no hacía falta la ventana de disputa y ocupaban el historial.
const CANCELADA_RETENCION_MS = 30 * 60 * 1000;

// Interruptor de seguridad de la purga: en `true` la función cuenta y loguea
// lo que borraría, pero no borra nada. Se usó así en el primer despliegue para
// medir el impacto real contra producción antes de una operación irreversible
// (la base no tiene Point-in-Time Recovery); el dry run reportó 3 documentos,
// todos canceladas de más de 24 h, y con eso validado se activó el borrado.
// Volver a ponerlo en `true` si alguna vez hay que auditar qué borraría.
const PURGA_CANCELADAS_DRY_RUN = false;

/**
 * Cloud Function HTTP: cancela una solicitud en estado 'buscando' cuando el
 * cliente cierra la app por completo (swipe en el selector de apps
 * recientes de Android).
 *
 * Se invoca desde un job de WorkManager encolado nativamente en
 * MainActivity.onTaskRemoved (ver android/app/.../MainActivity.kt +
 * CancelSolicitudWorker.kt). WorkManager persiste el job en su propia base
 * de datos y lo ejecuta aunque el proceso Android muera justo después —
 * a diferencia de cualquier Timer/callback en Dart, que muere con el
 * proceso sin llegar a escribir en Firestore.
 *
 * Validación: exige el secreto compartido de `CancelSolicitudWorker.kt` en
 * el header `X-Cancel-Worker-Secret` (auditoría de seguridad, ver
 * `cancelWorkerSecret` arriba — antes este endpoint no comprobaba identidad
 * alguna) y, además, solo cancela si `clienteId` coincide con el dueño real
 * de la solicitud y si sigue en estado 'buscando' (evita tocar viajes ya
 * asignados/en curso ante una llamada tardía, duplicada o manipulada).
 */
exports.cancelarSolicitudPorCierreApp = onRequest(
  { region: "us-central1", secrets: [cancelWorkerSecret] },
  async (req, res) => {
    if (req.get("X-Cancel-Worker-Secret") !== cancelWorkerSecret.value()) {
      res.status(401).send("no autorizado");
      return;
    }

    const solicitudId = (
      req.query.solicitudId ||
      (req.body && req.body.solicitudId) ||
      ""
    ).toString();
    const clienteId = (
      req.query.clienteId ||
      (req.body && req.body.clienteId) ||
      ""
    ).toString();

    if (!solicitudId || !clienteId) {
      res.status(400).send("Faltan parámetros solicitudId/clienteId");
      return;
    }

    try {
      const db = getFirestore();
      const docRef = db.collection("solicitudes").doc(solicitudId);
      const doc = await docRef.get();

      if (!doc.exists) {
        res.status(200).send("no-op: solicitud no existe");
        return;
      }

      const data = doc.data();
      const estado = (data.estado || data.status || "").toString().toLowerCase();
      const rawCliente = data.cliente;
      const docClienteId = (
        (rawCliente && typeof rawCliente === "object"
          ? rawCliente.id || rawCliente.uid
          : null) ||
        data.clienteId ||
        data.userId ||
        ""
      ).toString();

      if (docClienteId !== clienteId) {
        res.status(403).send("no-op: cliente no coincide");
        return;
      }

      if (estado !== "buscando") {
        res.status(200).send(`no-op: estado actual '${estado}'`);
        return;
      }

      // "Avísame cuando haya un conductor": el cliente se fue a propósito.
      if (data.avisarAlEncontrar === true) {
        res.status(200).send("no-op: el cliente pidió que le avisen");
        return;
      }

      await docRef.update({
        estado: "cancelado",
        cancelledAt: FieldValue.serverTimestamp(),
        cancelReason: "app_cerrada",
      });
      console.log(
        `🛑 Solicitud ${solicitudId} cancelada por cierre de app (cliente ${clienteId}).`
      );

      // El borrado ya no es inmediato: lo hace `purgarSolicitudesCanceladas`
      // (scheduled, 24 h de retención) como con cualquier otra cancelación —
      // antes este endpoint borraba a los 2 s con `if (!auth)`, sin dejar
      // ventana de auditoría ni margen ante un accept en curso.
      res.status(200).send("ok: cancelada");
    } catch (err) {
      console.error("❌ Error en cancelarSolicitudPorCierreApp:", err.message);
      res.status(500).send(`error: ${err.message}`);
    }
  }
);

// Activa los viajes programados a los que ya les toca buscar conductor. Va
// dentro de la tarea de cada 2 min y no en una propia: Cloud Scheduler da 3
// tareas gratis y ya hay 3. Reinicia `createdAt`: los plazos de búsqueda
// corren desde que empieza a buscar, no desde que se programó.
async function activarViajesProgramados(db) {
  try {
    const hasta = Timestamp.fromMillis(Date.now() + ANTICIPACION_PROGRAMADA_MS);
    const snap = await db
      .collection("solicitudes")
      .where("estado", "==", "programada")
      .where("programadaPara", "<=", hasta)
      .get();
    if (snap.empty) return;

    // Eliminar la cuenta no toca las solicitudes: el viaje de una cuenta que ya
    // no existe no debe salir a buscar conductor.
    const clientes = await db.getAll(
      ...snap.docs.map((doc) =>
        db.collection("usuarios").doc(String(extractClienteId(doc.data())))
      )
    );
    const clienteActivo = new Map(
      snap.docs.map((doc, i) => [
        doc.id,
        clientes[i].exists && clientes[i].get("deshabilitado") !== true,
      ])
    );

    await commitEnLotes(db, snap.docs, (batch, doc) => {
      batch.update(
        doc.ref,
        clienteActivo.get(doc.id)
          ? {
              estado: "buscando",
              createdAt: FieldValue.serverTimestamp(),
              updatedAt: FieldValue.serverTimestamp(),
            }
          : {
              estado: "cancelado",
              cancelledAt: FieldValue.serverTimestamp(),
              cancelReason: "cuenta_no_disponible",
            }
      );
    });
    console.log(`🕒 ${snap.size} viaje(s) programado(s) procesado(s).`);
  } catch (err) {
    console.error("❌ Error activando viajes programados:", err.message);
  }
}

/**
 * Una vez por búsqueda (vuelve a contar si se activa un viaje programado), a
 * todos los administradores: reemplaza en la bandeja el de "Nueva solicitud".
 */
async function avisarSinAceptar(db, doc, ahora) {
  const data = doc.data();
  const desde = data.createdAt.toMillis();
  if (!(await unaVez({ id: `${doc.id}_${desde}` }, "avisarSinAceptar", { db }))) return;
  await avisarAdministradores(db, {
    ...avisoSinAceptar(data, ahora - desde),
    type: "solicitud_sin_aceptar",
    entidad: doc.id,
    claveBandeja: claveNotificacion("solicitud_admin", doc.id),
    extraData: { solicitudId: doc.id },
  });
}

exports.cancelarSolicitudesBuscandoInactivas = onSchedule(
  {
    schedule: "every 2 minutes",
    region: "us-central1",
    timeoutSeconds: 60,
  },
  async () => {
    const db = getFirestore();
    await activarViajesProgramados(db);

    const ahora = Date.now();
    // Desde los 3 min para avisar a los administradores; se cancelan después.
    const cutoff = Timestamp.fromMillis(ahora - SIN_ACEPTAR_MS);

    let snap;
    try {
      snap = await db
        .collection("solicitudes")
        .where("estado", "==", "buscando")
        .where("createdAt", "<=", cutoff)
        .get();
    } catch (err) {
      console.error(
        "❌ Error consultando solicitudes 'buscando' vencidas:",
        err.message
      );
      return null;
    }

    if (snap.empty) return null;

    // Se cancelan a los 15 min; las de "Avísame", a los 30.
    const vence = (data) => motivoDeVencimiento(data, data.createdAt.toMillis(), ahora);
    const vencidas = snap.docs.filter((doc) => vence(doc.data()));

    // Antes que los avisos, que tardan, y volviendo a leer cada una: un
    // conductor pudo aceptarla después de la consulta.
    const canceladas = await Promise.all(vencidas.map(({ ref }) =>
      db.runTransaction(async (tx) => {
        const actual = (await tx.get(ref)).data();
        const motivo = actual && actual.estado === "buscando" ? vence(actual) : null;
        if (!motivo) return false;
        tx.update(ref, {
          estado: "cancelado",
          cancelledAt: FieldValue.serverTimestamp(),
          cancelReason: motivo,
        });
        return true;
      }).catch((err) => {
        console.error(`❌ Error cancelando la solicitud vencida ${ref.id}:`, err.message);
        return false;
      })));
    if (vencidas.length > 0) {
      console.log(
        `🛑 ${canceladas.filter(Boolean).length} solicitud(es) 'buscando' canceladas por inactividad.`
      );
    }

    for (const doc of snap.docs) {
      if (!vence(doc.data())) await avisarSinAceptar(db, doc, ahora);
    }

    // El borrado NO se hace acá. Antes esta función esperaba 5 s con un
    // `setTimeout` (tiempo de ejecución facturado, y contra un timeout de 60 s)
    // y borraba solo las que ella misma acababa de cancelar — las canceladas
    // por el cliente quedaban para siempre. Ahora lo hace
    // `purgarSolicitudesCanceladas`, que barre TODAS las canceladas por
    // igual, sea quien sea que las canceló.

    return null;
  }
);

// Borra las marcas vencidas de `unaVez` (eventos_procesados) y los cupos
// de `consumirCupo` (limites). Corre dentro de `purgarSolicitudesCanceladas`
// y no como tarea programada propia: Cloud Scheduler da 3 tareas gratis por
// cuenta y ya hay 3 (esta, cancelar búsquedas inactivas y vencer
// membresías); una cuarta se cobraría. Firestore tiene TTL nativo, pero
// activarlo requiere gcloud/consola.
async function purgarRegistrosVencidos(db) {
  const ahora = Timestamp.now();
  for (const coleccion of ["eventos_procesados", "limites"]) {
    try {
      const snap = await db
        .collection(coleccion)
        .where("expiraEn", "<=", ahora)
        .limit(2000)
        .get();
      if (snap.empty) continue;
      await commitEnLotes(db, snap.docs, (batch, doc) => batch.delete(doc.ref));
      console.log(`🧹 ${snap.size} registro(s) vencido(s) borrado(s) de ${coleccion}.`);
    } catch (err) {
      console.error(`❌ purgarRegistrosVencidos (${coleccion}):`, err.message);
    }
  }
}

// Purga las solicitudes canceladas: la colección debe guardar solo viajes
// activos y terminados. Cubre las tres formas de cancelar —el botón del
// cliente, el corte por inactividad de la app y el timeout de
// `cancelarSolicitudesBuscandoInactivas`— porque filtra por estado, no por
// quién canceló.
//
// Se hace server-side y no desde la app a propósito: `firestore.rules` tiene
// `allow delete: if false` en `solicitudes` y así se queda. La base de
// producción no tiene Point-in-Time Recovery, así que un borrado duro es
// irrecuperable; dárselo al cliente sería superficie de ataque nueva para algo
// que el Admin SDK ya puede hacer sin pasar por las reglas. Además, borrar en
// el momento de cancelar compite con un conductor que estuviera aceptando en
// ese instante — la retención de 30 min cierra esa carrera por completo.
//
// Cada 10 min: una cancelada vive entre 30 y 40 min. Cuesta ~144 lecturas/día
// cuando no hay nada que borrar.
exports.purgarSolicitudesCanceladas = onSchedule(
  {
    schedule: "every 10 minutes",
    region: "us-central1",
    timeoutSeconds: 120,
  },
  async () => {
    const db = getFirestore();
    // Va primero: el resto de la función sale temprano cuando no hay
    // canceladas que borrar.
    await purgarRegistrosVencidos(db);
    const cutoff = Timestamp.fromMillis(Date.now() - CANCELADA_RETENCION_MS);

    let snap;
    try {
      snap = await db
        .collection("solicitudes")
        .where("estado", "==", "cancelado")
        .where("cancelledAt", "<=", cutoff)
        .get();
    } catch (err) {
      console.error(
        "❌ Error consultando solicitudes canceladas a purgar:",
        err.message
      );
      return null;
    }

    // Las canceladas en ruta se quedan: salen en el historial de los dos.
    const docs = snap.docs.filter((d) => !seConservaCancelada(d.data()));
    if (docs.length === 0) {
      console.log("✅ Sin solicitudes canceladas de más de 30 min que purgar.");
      return null;
    }

    if (PURGA_CANCELADAS_DRY_RUN) {
      console.log(
        `🔎 DRY RUN: se borrarían ${docs.length} solicitud(es) cancelada(s) ` +
          `de más de 30 min. Ids: ${docs
            .slice(0, 20)
            .map((d) => d.id)
            .join(", ")}${docs.length > 20 ? " …" : ""}`
      );
      return null;
    }

    try {
      // Primero la posición: borrar la solicitud no borra lo que tiene dentro.
      await commitEnLotes(db, docs, (batch, doc) =>
        batch.delete(doc.ref.collection("vivo").doc("posicion")));
      await commitEnLotes(db, docs, (batch, doc) => batch.delete(doc.ref));
      console.log(
        `🗑️ ${docs.length} solicitud(es) cancelada(s) purgada(s) (>30 min).`
      );
    } catch (err) {
      console.error("❌ Error purgando solicitudes canceladas:", err.message);
    }

    return null;
  }
);

// Membresías vencidas (hasta la entrada en vigor). Antes era la tarea
// `expirarMembresiasVencidas`: el Timer de la app del conductor solo corre
// con la app abierta, así que sin esto `membresia` quedaba 'activa' para
// siempre. Mismos campos que revoca el admin a mano.
async function expirarMembresias(db) {
  const snap = await db
    .collection("usuarios")
    .where("membresia", "==", "activa")
    .where("membresiaVence", "<=", Timestamp.now())
    .get();
  if (snap.empty) return;
  await commitEnLotes(db, snap.docs, (batch, doc) => {
    batch.update(doc.ref, {
      membresia: "",
      servicioActivo: false,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
  console.log(`🛑 ${snap.size} membresía(s) de conductor expiradas por vencimiento.`);
}

/**
 * Reintento de cobros (RF-13): cada `carreraActiva` asignada hace más de
 * 30 min se vuelve a liquidar (lo normal es que ya la haya liquidado el
 * disparador; esto cubre los que fallaron). A las 72 h sin liquidar queda
 * `porRevisar` y no se reintenta más: lo corrige un ajuste (RF-33).
 */
async function reintentarCobros(db, config) {
  const ahora = Date.now();
  const query = db
    .collection("conductores_estado")
    .where("carreraActiva.asignadaEn", "<=", Timestamp.fromMillis(ahora - 30 * 60 * 1000));
  await porPaginas(query, async (doc) => {
    const activa = doc.get("carreraActiva");
    // Ya en revisión: ni se reintenta ni se abre transacción.
    if (!activa || !activa.id || activa.revisar) return;
    try {
      await liquidarCarrera(db, doc.id, activa.id, { config, ahora });
    } catch (err) {
      await contarFalloCobro(db, doc.id, activa.id, err);
      // El fallo no cuenta para el plazo: a las 72 h, a revisión igual.
      await db.runTransaction(async (tx) => marcarSiVencido(tx, doc.ref, (await tx.get(doc.ref)).data(), activa.id, ahora))
        .catch((e) => console.error(`❌ Revisión del cobro de ${activa.id}: ${e.message}`));
    }
  });
}

/**
 * Conciliación de recargas (RF-51): las de `wompi.porConciliar` se consultan a
 * Wompi, por si el evento se perdió. A las 72 h sin aprobación (o 1 h después de
 * vencer el enlace, si nadie intentó pagar) queda `vencida`; si
 * después llega la aprobación, `wompiEventos` la acredita igual (RF-28).
 */
async function conciliarRecargas(db, llavePrivada) {
  const conciliar = async (doc) => {
    try {
      const recarga = doc.data();
      const { lista, sinPagos } = await wompi.buscarTransacciones(llavePrivada, doc.id, Object.keys(recarga.transacciones || {}));
      for (const t of wompi.porProcesar(recarga, lista)) await procesarTransaccion(db, t);
      if (!wompi.vence(recarga, Date.now(), { sinPagos })) return;
      await db.runTransaction(async (tx) => {
        const actual = await tx.get(doc.ref);
        if (wompi.vence(actual.data() || {}, Date.now(), { sinPagos })) tx.update(doc.ref, { estado: "vencida" });
      });
    } catch (err) {
      console.error(`❌ Conciliando la recarga ${doc.id}: ${err.message}`);
    }
  };
  for (const query of wompi.porConciliar(db, Date.now())) await porPaginas(query, conciliar);
}

/**
 * Recorre [query] de a [pagina] documentos y llama [fn] con [paralelo] a la
 * vez. [fn] maneja sus propios errores. Pagina con cursor y no con un
 * `limit` fijo: los que se saltan (en revisión) no tapan a los demás.
 */
async function porPaginas(query, fn, { pagina = 200, paralelo = 10 } = {}) {
  let ultimo = null;
  do {
    const snap = await (ultimo ? query.startAfter(ultimo) : query).limit(pagina).get();
    for (let i = 0; i < snap.docs.length; i += paralelo) {
      await Promise.all(snap.docs.slice(i, i + paralelo).map(fn));
    }
    ultimo = snap.size === pagina ? snap.docs[pagina - 1] : null;
  } while (ultimo);
}

/**
 * Fotos de tarjetas de propiedad nunca registradas por `tarjetaEnviar` (la
 * app se cerró o falló el envío): las sin `registrado` de más de 1 h (004
 * D-25, RF-39). ponytail: lista `tarjetas/` entera cada 30 min; si pasa de
 * ~50.000 archivos, guardar la última pasada y listar solo lo nuevo.
 */
async function barrerTarjetas() {
  const bucket = getStorage().bucket();
  const [archivos] = await bucket.getFiles({ prefix: "tarjetas/" });
  const sinMarca = tarjetas.huerfanas(archivos, Date.now());
  if (!sinMarca.length) return;
  const db = getFirestore();
  const uids = [...new Set(sinMarca.map((n) => n.split("/")[1]))];
  const estados = new Map(await Promise.all(uids.map(async (uid) =>
    [uid, (await db.collection("conductores_estado").doc(uid).get()).data()])));
  const nombres = sinMarca.filter((n) => !tarjetas.enUso(estados.get(n.split("/")[1]), n));
  await Promise.all(nombres.map((n) => bucket.file(n).delete().catch((err) =>
    console.error(`❌ No se pudo borrar ${n}: ${err.message}`))));
  if (nombres.length) console.log(`🧹 ${nombres.length} foto(s) de tarjetas sin envío borradas.`);
}

/**
 * Única tarea cada 30 min (D-10; reemplaza a `expirarMembresiasVencidas`,
 * así siguen siendo 3 tareas programadas, las gratis de Cloud Scheduler).
 * Vence membresías solo hasta el fin de la membresía (D-10b).
 * Cada parte va por su cuenta: si una falla, las otras corren igual.
 */
exports.tareasCada30Min = onSchedule(
  {
    schedule: "every 30 minutes",
    region: "us-central1",
    timeoutSeconds: 300,
    secrets: [wompiPrivateKey],
  },
  async () => {
    const db = getFirestore();
    const config = await leerConfigComision(db);
    const partes = [
      ["membresías", () => (siguenMembresias(config, Date.now()) ? expirarMembresias(db) : null)],
      ["recargas", () => conciliarRecargas(db, wompiPrivateKey.value())],
      ["cobros", () => reintentarCobros(db, config)],
      ["tarjetas", barrerTarjetas],
      ["recordatorios", () => (recordatorios.tocaRevisar(Date.now())
        ? recordatorios.enviarRecordatorios(db, (mensajes) => getMessaging().sendEach(mensajes)) : null)],
    ];
    for (const [nombre, parte] of partes) {
      try {
        await parte();
      } catch (err) {
        console.error(`❌ tareasCada30Min (${nombre}): ${err.message}`);
      }
    }
    return null;
  }
);

/**
 * Callable: proxy server-side de Google Directions API.
 *
 * Reemplaza la key hardcodeada que antes vivía en
 * lib/features/trip_tracking_cliente/services/map_service.dart (extraíble
 * del APK/IPA por cualquiera vía reversing). Acá la key nunca se compila en
 * el cliente: se guarda en Secret Manager y solo existe en memoria del
 * proceso de la función.
 *
 * Requiere sesión de Firebase Auth (cliente o conductor) para evitar que un
 * tercero use este proxy como Directions API gratis a costa de tu cuota.
 */
// Promoción del admin: queda en `promociones` (la app la muestra como modal
// en el inicio, una sola vez, mientras esté vigente) y además se avisa por
// push al tema de su público. La app se suscribe a `promos_clientes` o
// `promos_conductores` según su rol (`FcmService.sincronizarPromos`), así
// que no hace falta recorrer tokens. Solo un admin puede mandarla: el rol se
// lee de `usuarios/{uid}.rol`, igual que `isAdminRole()` en las reglas.
const PROMOCIONES_POR_HORA = 5;
const MENSAJES_POR_HORA = 10;

const TEMAS_PROMO = {
  clientes: "'promos_clientes' in topics",
  conductores: "'promos_conductores' in topics",
  todos: "'promos_clientes' in topics || 'promos_conductores' in topics",
};

/**
 * Corta la llamada si [uid] no es administrador. Solo `rol`, igual que
 * `isAdminRole()` en las reglas: `role` lo puede escribir el propio usuario.
 */
async function exigirAdmin(db, uid) {
  const perfil = await db.collection("usuarios").doc(uid).get();
  if (!["admin", "administrador"].includes(rolDe({ rol: perfil.get("rol") }))) {
    throw new HttpsError("permission-denied", "Solo un administrador.");
  }
}

/**
 * Enviar una promoción. Las pruebas van por `enviarPromocionPrueba`, una
 * función aparte: si no está publicada, la app falla en vez de mandarla a
 * todos.
 */
async function crearPromocion(request, esPrueba) {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "Se requiere sesión iniciada.");
    }
    const db = getFirestore();
    await exigirAdmin(db, uid);

    // Tope por admin: llega a todos los usuarios, así que una cuenta
    // comprometida (o un doble toque repetido) no puede mandar decenas.
    const cupo = await consumirCupo(`enviarPromocion:${uid}`, {
      max: PROMOCIONES_POR_HORA,
      ventanaMs: 60 * 60 * 1000,
    });
    if (!cupo.permitido) {
      const minutos = Math.max(1, Math.ceil(cupo.reintentarEnMs / 60000));
      throw new HttpsError(
        "resource-exhausted",
        `Llegaste al límite de ${PROMOCIONES_POR_HORA} promociones por hora. ` +
          `Podrás enviar otra en ${minutos} min.`
      );
    }

    const titulo = String(request.data?.titulo ?? "").trim().slice(0, 80);
    const cuerpo = String(request.data?.cuerpo ?? "").trim().slice(0, 300);
    const imagenUrl = String(request.data?.imagenUrl ?? "").trim();
    const audiencia = String(request.data?.audiencia ?? "todos");
    const diasVigencia = Number(request.data?.diasVigencia ?? 3);
    // Prueba: solo les llega a estos, antes de mandarla a todos.
    const pruebaPara = esPrueba && Array.isArray(request.data?.pruebaPara) ? [...new Set(request.data.pruebaPara)] : [];
    if ((esPrueba && !pruebaPara.length) || pruebaPara.length > 500 || !pruebaPara.every((u) => typeof u === "string" && u && !u.includes("/"))) {
      throw new HttpsError("invalid-argument", "Elige entre 1 y 500 usuarios.");
    }
    if (!titulo || !cuerpo) {
      throw new HttpsError("invalid-argument", "Faltan título o mensaje.");
    }
    if (!TEMAS_PROMO[audiencia]) {
      throw new HttpsError("invalid-argument", "Público inválido.");
    }
    if (imagenUrl && !imagenUrl.startsWith("https://")) {
      throw new HttpsError("invalid-argument", "Imagen inválida.");
    }
    if (!Number.isFinite(diasVigencia) || diasVigencia < 1 || diasVigencia > 30) {
      throw new HttpsError("invalid-argument", "Vigencia entre 1 y 30 días.");
    }

    let tokens = [];
    if (esPrueba) {
      const perfiles = await db.getAll(...pruebaPara.map((u) => db.collection("usuarios").doc(u)));
      const rol = { clientes: "cliente", conductores: "conductor" }[audiencia];
      const delPublico = (d) => !rol || (d.get("rol") || d.get("tipoUsuario") || "cliente") === rol;
      tokens = [...new Set(perfiles
        .filter((d) => delPublico(d) && recordatorios.recibe(d.data()))
        .map((d) => d.get("fcmToken"))
        .filter(Boolean))];
      if (!tokens.length) {
        throw new HttpsError(
          "failed-precondition",
          "Ninguno de los elegidos la puede recibir: revisa que sean del público marcado " +
            "y que no hayan apagado las promociones."
        );
      }
    }

    const vence = Timestamp.fromMillis(Date.now() + diasVigencia * 86400000);
    const ref = await db.collection("promociones").add({
      titulo,
      cuerpo,
      imagenUrl,
      audiencia,
      creadoPor: uid,
      creadoEn: FieldValue.serverTimestamp(),
      // Una prueba se guarda vencida: las versiones instaladas no la muestran.
      ...(pruebaPara.length
        ? { venceEn: Timestamp.fromMillis(0), pruebaPara, venceReal: vence }
        : { venceEn: vence }),
    });

    const { token, ...mensaje } = buildFcmMessage({
      title: titulo,
      body: cuerpo,
      type: "promo",
      entidad: ref.id,
      channelId: "taxi_system_channel",
      extraData: { promocionId: ref.id },
    });
    if (imagenUrl) mensaje.notification.image = imagenUrl;
    if (pruebaPara.length) {
      const { successCount } = await getMessaging().sendEachForMulticast({ ...mensaje, tokens });
      if (!successCount) {
        await ref.delete();
        throw new HttpsError(
          "failed-precondition",
          "La prueba no llegó a ningún teléfono: que los elegidos abran la app e inténtalo de nuevo."
        );
      }
      // Solo queda la última prueba: las versiones instaladas leen apenas las
      // 5 promociones más recientes y las pruebas taparían la vigente. Solo las
      // pruebas tienen `venceReal`.
      const anteriores = await db.collection("promociones")
        .where("venceReal", ">", Timestamp.fromMillis(0)).get();
      await Promise.all(anteriores.docs.filter((d) => d.id !== ref.id).map((d) => d.ref.delete()));
      console.log(`📣 Promoción de prueba ${ref.id} para ${pruebaPara.length} usuarios, por ${uid}.`);
      return { ok: true, id: ref.id };
    }
    const messageId = await getMessaging().send({
      ...mensaje,
      condition: TEMAS_PROMO[audiencia],
    });
    console.log(
      `📣 Promoción ${ref.id} (${audiencia}) enviada por ${uid}: "${titulo}" (${messageId})`
    );
    return { ok: true, id: ref.id };
}

const OPCIONES_PROMOCION = { region: "us-central1", timeoutSeconds: 15 };
exports.enviarPromocion = onCall(OPCIONES_PROMOCION, (request) => crearPromocion(request, false));
exports.enviarPromocionPrueba = onCall(OPCIONES_PROMOCION, (request) => crearPromocion(request, true));

/**
 * Mensaje libre del administrador: solo notificación, sin ventana en el
 * inicio. A un público (por su tema) o a los de `uids`. De tipo `promo` sin
 * `promocionId`, para que las versiones ya instaladas lo muestren. Devuelve a cuántos les llegó, o `null` si fue a un público.
 */
exports.enviarMensaje = onCall(
  { region: "us-central1", timeoutSeconds: 30 },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "Se requiere sesión iniciada.");
    }
    const db = getFirestore();
    await exigirAdmin(db, uid);

    const titulo = String(request.data?.titulo ?? "").trim().slice(0, 80);
    const cuerpo = String(request.data?.cuerpo ?? "").trim().slice(0, 300);
    const audiencia = String(request.data?.audiencia ?? "");
    const pedidos = request.data?.uids;
    const uids = Array.isArray(pedidos) ? [...new Set(pedidos)] : [];
    if (!titulo || !cuerpo) {
      throw new HttpsError("invalid-argument", "Faltan título o mensaje.");
    }
    if (audiencia === "usuarios") {
      if (!uids.length || uids.length > 500 || !uids.every((u) => typeof u === "string" && u && !u.includes("/"))) {
        throw new HttpsError("invalid-argument", "Elige entre 1 y 500 usuarios.");
      }
    } else if (!Object.hasOwn(TEMAS_PROMO, audiencia)) {
      throw new HttpsError("invalid-argument", "Público inválido.");
    }

    const cupo = await consumirCupo(`enviarMensaje:${uid}`, { max: MENSAJES_POR_HORA, ventanaMs: 60 * 60 * 1000 });
    if (!cupo.permitido) {
      const minutos = Math.max(1, Math.ceil(cupo.reintentarEnMs / 60000));
      throw new HttpsError(
        "resource-exhausted",
        `Llegaste al límite de ${MENSAJES_POR_HORA} mensajes por hora. Podrás enviar otro en ${minutos} min.`
      );
    }

    const { token, ...mensaje } = buildFcmMessage({
      title: titulo,
      body: cuerpo,
      type: "promo",
      // Uno nuevo no reemplaza al anterior en la bandeja.
      entidad: `mensaje_${Date.now()}`,
      channelId: "taxi_system_channel",
      // No es publicidad en silencio: sale arriba como un aviso de la app. El
      // tipo sigue siendo `promo` para las versiones ya instaladas.
      canal: CANALES.avisos,
    });
    if (audiencia !== "usuarios") {
      await getMessaging().send({ ...mensaje, condition: TEMAS_PROMO[audiencia] });
      console.log(`📣 Mensaje (${audiencia}) enviado por ${uid}: "${titulo}"`);
      return { ok: true, enviados: null };
    }
    const perfiles = await db.getAll(...uids.map((u) => db.collection("usuarios").doc(u)));
    const tokens = [...new Set(perfiles.filter((d) => recordatorios.recibe(d.data())).map((d) => d.get("fcmToken")))];
    const enviados = tokens.length
      ? (await getMessaging().sendEachForMulticast({ ...mensaje, tokens })).successCount : 0;
    console.log(`📣 Mensaje a ${enviados} de ${uids.length} usuarios enviado por ${uid}: "${titulo}"`);
    return { ok: true, enviados };
  }
);

/**
 * Recordatorio de vencimiento a los conductores que el admin elige en
 * "Membresías" (`uids`). Las fechas se leen aquí: la app solo dice a quiénes.
 */
exports.recordarMembresias = onCall(
  { region: "us-central1", timeoutSeconds: 30 },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "Se requiere sesión iniciada.");
    }
    const db = getFirestore();
    await exigirAdmin(db, uid);

    const uids = request.data?.uids;
    const validos =
      Array.isArray(uids) &&
      uids.length > 0 &&
      uids.length <= MAX_RECORDATORIOS &&
      uids.every((id) => typeof id === "string" && id && !id.includes("/"));
    if (!validos) {
      throw new HttpsError("invalid-argument", "Lista de conductores inválida.");
    }

    const cupo = await consumirCupo(`recordarMembresias:${uid}`, {
      max: 10,
      ventanaMs: 60 * 60 * 1000,
    });
    if (!cupo.permitido) {
      const minutos = Math.max(1, Math.ceil(cupo.reintentarEnMs / 60000));
      throw new HttpsError(
        "resource-exhausted",
        `Ya enviaste varios recordatorios. Podrás enviar otro en ${minutos} min.`
      );
    }

    const docs = await db.getAll(
      ...[...new Set(uids)].map((id) => db.collection("usuarios").doc(id))
    );
    const ahora = Date.now();
    const config = await leerConfigComision(db);
    const mensajes = [];
    for (const doc of docs) {
      const data = doc.data();
      // Desde el fin de la membresía no hay nada que recordar (RF-57).
      const texto = recordatorioPara(data, doc.id, config, ahora);
      if (!texto || !data.fcmToken) continue;
      mensajes.push(
        buildFcmMessage({
          token: data.fcmToken,
          ...texto,
          type: "membresia_por_vencer",
          entidad: doc.id,
        })
      );
    }
    if (mensajes.length === 0) return { enviados: 0 };
    const resp = await getMessaging().sendEach(mensajes);
    console.log(`⏰ Recordatorio de membresía: ${resp.successCount}/${docs.length}, por ${uid}.`);
    return { enviados: resp.successCount };
  }
);

// ── Estadísticas del panel del admin ──────────────────────────────────
// Cuentan en el día (hora de Colombia) en que se CREÓ la solicitud, así un
// viaje que termina pasada la medianoche no descuadra creadas vs.
// completadas de ese día.
//
// Firestore entrega "al menos una vez": `unaVez` evita sumar dos veces el
// mismo evento.

function msDeCreacion(data, respaldoMs) {
  const t = data.createdAt;
  return t && typeof t.toMillis === "function" ? t.toMillis() : respaldoMs;
}

exports.estadisticasSolicitudCreada = onDocumentCreated(
  { document: "solicitudes/{solicitudId}", region: "us-central1" },
  async (event) => {
    const data = event.data?.data();
    if (!data) return;
    // Un viaje programado cuenta el día que sale a buscar, no el que se pidió
    // (ver `estadisticasSolicitudEstado`).
    if (normalizeEstado(data.estado) === "programada") return;
    if (!(await unaVez(event, "estadisticasSolicitudCreada"))) return;
    await sumarSolicitudCreada(data, Date.parse(event.time));
  }
);

async function sumarSolicitudCreada(data, respaldoMs) {
  const { dia, hora } = diaYHoraColombia(msDeCreacion(data, respaldoMs));
  const clienteId = extractClienteId(data);
  try {
    await getFirestore()
      .collection("estadisticas_diarias")
      .doc(dia)
      .set(
        {
          fecha: dia,
          creadas: FieldValue.increment(1),
          porHora: { [hora]: FieldValue.increment(1) },
          ...(clienteId ? { clientes: FieldValue.arrayUnion(clienteId) } : {}),
          actualizadoEn: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
  } catch (err) {
    console.error("❌ sumarSolicitudCreada:", err.message);
  }
}

alCambiarSolicitud(
  "estadisticasSolicitudEstado",
  async (event) => {
    const antes = event.data?.before.data();
    const despues = event.data?.after.data();
    if (!antes || !despues) return;
    const estadoAntes = normalizeEstado(antes.estado);
    const estadoDespues = normalizeEstado(despues.estado);
    if (estadoAntes === "programada") {
      // Un programado que nunca salió a buscar no es una solicitud del día.
      if (estadoDespues !== "buscando") return;
      if (!(await unaVez(event, "estadisticasSolicitudProgramada"))) return;
      await sumarSolicitudCreada(despues, Date.parse(event.time));
      return;
    }
    const contador = resultadoNuevo(estadoAntes, estadoDespues);
    if (!contador) return;
    const { dia } = diaYHoraColombia(
      msDeCreacion(despues, Date.parse(event.time))
    );
    if (!(await unaVez(event, "estadisticasSolicitudEstado"))) return;
    try {
      await getFirestore()
        .collection("estadisticas_diarias")
        .doc(dia)
        .set(
          {
            fecha: dia,
            [contador]: FieldValue.increment(1),
            actualizadoEn: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
    } catch (err) {
      console.error("❌ estadisticasSolicitudEstado:", err.message);
    }
  }
);

exports.getDirectionsRoute = onCall(
  { region: "us-central1", secrets: [googleDirectionsKey], timeoutSeconds: 10 },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere sesión iniciada.");
    }

    const { originLat, originLng, destLat, destLng } = request.data || {};
    if (
      typeof originLat !== "number" ||
      typeof originLng !== "number" ||
      typeof destLat !== "number" ||
      typeof destLng !== "number"
    ) {
      throw new HttpsError(
        "invalid-argument",
        "originLat/originLng/destLat/destLng son requeridos y deben ser numéricos."
      );
    }

    const url = new URL(
      "https://maps.googleapis.com/maps/api/directions/json"
    );
    url.searchParams.set("origin", `${originLat},${originLng}`);
    url.searchParams.set("destination", `${destLat},${destLng}`);
    url.searchParams.set("mode", "driving");
    url.searchParams.set("units", "metric");
    url.searchParams.set("alternatives", "false");
    url.searchParams.set("key", googleDirectionsKey.value());

    let resp;
    try {
      resp = await fetch(url, { signal: AbortSignal.timeout(6000) });
    } catch (err) {
      throw new HttpsError(
        "unavailable",
        `No se pudo contactar Directions API: ${err.message}`
      );
    }

    if (!resp.ok) {
      throw new HttpsError(
        "unavailable",
        `Directions API respondió ${resp.status}`
      );
    }

    const body = await resp.json();
    const route = body.routes && body.routes[0];
    const encoded = route && route.overview_polyline && route.overview_polyline.points;
    if (!encoded) {
      throw new HttpsError("not-found", "No se encontró una ruta.");
    }

    return { encodedPolyline: encoded };
  }
);

// Centro aproximado de Ocaña (Norte de Santander) + radio en metros que cubre
// el casco urbano y alrededores cercanos (Libano al norte, Apartaderos al
// sur, El Hatillo/Venadillo al este) según el mapa de referencia del cliente.
const OCANA_CENTER = { lat: 8.2488503, lng: -73.3471543 };
const OCANA_RADIUS_METERS = 9000;

/**
 * Callable: Google Places Autocomplete restringido al radio de Ocaña.
 *
 * Evita que el buscador de destino sugiera direcciones de otra ciudad (lo
 * que confunde al usuario en una app de alcance local). `strictbounds=true`
 * hace que Google descarte resultados fuera del círculo en vez de solo
 * "preferirlos" (locationBias sin strict permitiría igual resultados
 * lejanos si no hay nada cerca que calce con el texto).
 *
 * Solo devuelve descripción + placeId (no coordenadas): pedir Place Details
 * por cada sugerencia mientras el usuario todavía escribe multiplicaría el
 * costo por nada; los detalles se piden una sola vez, cuando toca una.
 */
exports.searchPlacesOcana = onCall(
  { region: "us-central1", secrets: [googleDirectionsKey], timeoutSeconds: 10 },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere sesión iniciada.");
    }

    const query = ((request.data || {}).query || "").toString().trim();
    if (query.length < 2) {
      return { predictions: [] };
    }

    const url = new URL(
      "https://maps.googleapis.com/maps/api/place/autocomplete/json"
    );
    url.searchParams.set("input", query);
    url.searchParams.set("location", `${OCANA_CENTER.lat},${OCANA_CENTER.lng}`);
    url.searchParams.set("radius", String(OCANA_RADIUS_METERS));
    url.searchParams.set("strictbounds", "true");
    url.searchParams.set("components", "country:co");
    url.searchParams.set("language", "es");
    url.searchParams.set("key", googleDirectionsKey.value());

    let resp;
    try {
      resp = await fetch(url, { signal: AbortSignal.timeout(6000) });
    } catch (err) {
      throw new HttpsError(
        "unavailable",
        `No se pudo contactar Places API: ${err.message}`
      );
    }

    if (!resp.ok) {
      throw new HttpsError("unavailable", `Places API respondió ${resp.status}`);
    }

    const body = await resp.json();
    if (body.status !== "OK" && body.status !== "ZERO_RESULTS") {
      throw new HttpsError(
        "internal",
        `Places API status ${body.status}: ${body.error_message || ""}`
      );
    }

    const predictions = (body.predictions || []).map((p) => ({
      placeId: p.place_id,
      description: p.description,
      mainText: (p.structured_formatting || {}).main_text || p.description,
      secondaryText: (p.structured_formatting || {}).secondary_text || "",
    }));

    return { predictions };
  }
);

/**
 * Callable: Place Details — resuelve lat/lng + dirección formateada de un
 * placeId devuelto por searchPlacesOcana. Se llama solo cuando el usuario
 * toca una sugerencia, no en cada tecla.
 */
exports.getPlaceDetails = onCall(
  { region: "us-central1", secrets: [googleDirectionsKey], timeoutSeconds: 10 },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere sesión iniciada.");
    }

    const placeId = ((request.data || {}).placeId || "").toString().trim();
    if (!placeId) {
      throw new HttpsError("invalid-argument", "placeId es requerido.");
    }

    const url = new URL("https://maps.googleapis.com/maps/api/place/details/json");
    url.searchParams.set("place_id", placeId);
    url.searchParams.set("fields", "geometry,formatted_address,name");
    url.searchParams.set("language", "es");
    url.searchParams.set("key", googleDirectionsKey.value());

    let resp;
    try {
      resp = await fetch(url, { signal: AbortSignal.timeout(6000) });
    } catch (err) {
      throw new HttpsError(
        "unavailable",
        `No se pudo contactar Places API: ${err.message}`
      );
    }

    if (!resp.ok) {
      throw new HttpsError("unavailable", `Places API respondió ${resp.status}`);
    }

    const body = await resp.json();
    if (body.status !== "OK") {
      throw new HttpsError(
        "not-found",
        `Places API status ${body.status}: ${body.error_message || ""}`
      );
    }

    const result = body.result || {};
    const location = (result.geometry || {}).location;
    if (!location) {
      throw new HttpsError("not-found", "El lugar no tiene coordenadas.");
    }

    return {
      lat: location.lat,
      lng: location.lng,
      formattedAddress: result.formatted_address || "",
      name: result.name || "",
    };
  }
);

// ---------------------------------------------------------------------------
// Asignación desde el servidor (spec 001 D-1). Desde la entrada en vigor (o
// para el grupo de prueba `config/comision.pruebas`) solo estas funciones
// asignan conductor y escriben contraofertas; antes (fase previa, D-14),
// revisan lo mismo salvo el saldo: la membresía ya no cuenta. Los rechazos
// llevan `details.motivo`: `saldo` (+`saldoExigido`), `valor_cambio`
// (+`valorNuevo`), `no_disponible`, `no_habilitado`, `carrera_activa` o
// `identidad` (+`identidad`, el estado del servidor; D-15) o `tarjeta` (004 D-21).
// ---------------------------------------------------------------------------

function sesion(request) {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Se requiere sesión iniciada.");
  return uid;
}

exports.aceptarSolicitud = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  (request) => asignacion.aceptar(getFirestore(), sesion(request), request.data)
);

exports.enviarContraoferta = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  (request) => asignacion.contraofertar(getFirestore(), sesion(request), request.data)
);

exports.aceptarContraoferta = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  (request) => asignacion.aceptarOferta(getFirestore(), sesion(request), request.data)
);

// ---------------------------------------------------------------------------
// Copias en `conductores_estado/{uid}` y presencia (spec 001 RF-2, RF-65).
// Las reglas y las funciones leen la condición solo de ese documento; estas
// copias tardan unos segundos (riesgo aceptado en el plan, sección 12).
// ---------------------------------------------------------------------------

/**
 * Copia `usuarios/{uid}.deshabilitado` y aplica el cambio de foto (002 RF-26,
 * RF-31, RF-32). Solo cuando cambian: un perfil se escribe a menudo (token,
 * conectado) y esto no debe gastar una lectura ni una escritura cada vez. Va
 * para cualquier rol: un cliente deshabilitado puede pasar a conductor, y la
 * foto se cambia también desde el modo cliente.
 *
 * Spec 004: copia el rol en `rolCuenta` si ya hay estado (D-8), anota cada
 * envío de "Ser conductor" en `registro` (D-6) y detecta el "Quitar
 * conductor" del panel 1.0.13 (D-11). Sus propias escrituras (rechazo de un
 * registro, `quitarConductor`) no dejan nada que quitar: no se registran dos
 * veces.
 */
exports.onUsuarioConductorCambiado = onDocumentWritten(
  { document: "usuarios/{uid}", region: "us-central1" },
  async (event) => {
    const uid = event.params.uid;
    const antes = event.data.before.exists ? event.data.before.data() : null;
    const despues = event.data.after.exists ? event.data.after.data() : null;
    if (!despues) return null;
    const db = getFirestore();
    const ref = db.collection("conductores_estado").doc(uid);

    const deshabilitado = despues.deshabilitado === true;
    if ((antes?.deshabilitado === true) !== deshabilitado) {
      await ref.set({ deshabilitado }, { merge: true });
    }

    const rol = registro.rolCuenta(despues);
    if (rol !== registro.rolCuenta(antes) && (rol === "cliente" || rol === "conductor")) {
      // `update` no crea el documento: sin estado no hay nada que etiquetar.
      await ref.update({ rolCuenta: rol }).catch((e) => {
        if (e.code !== 5) throw e; // NOT_FOUND
      });
    }

    if (registro.esEnvioDeRegistro(antes, despues)) {
      const anotado = await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        // `tarjetaEnviar` escribió perfil y registro en el mismo commit, con la misma hora (D-24).
        const previo = snap.get("registro");
        const hora = ms(despues.solicitudConductorAt);
        if (previo && previo.origen === "app" && hora != null && ms(previo.enviadoEn) === hora) return false;
        tx.set(ref, {
          ...registro.cambiosPorEnvio(snap.data(), FieldValue.serverTimestamp()),
          ...tarjetas.soltarDelRegistro(snap.data(), despues, { borrar: FieldValue.delete() }),
        }, { merge: true });
        return true;
      });
      if (anotado) console.log(`🚗 ${uid} envió su registro de conductor (sin tarjeta).`);
    }

    if (registro.esQuitarDePanelAnterior(antes, despues)) {
      const quitada = await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        const c = registro.quitarActivacion(snap.data(),
          { origen: "panel_anterior", por: null, borrar: FieldValue.delete() }, FieldValue.serverTimestamp());
        if (c) tx.set(ref, c, { merge: true });
        return c;
      });
      if (quitada) {
        await borrarFotosTarjeta("panel_anterior", uid, [tarjetas.carpetaTarjetas(uid)]);
        console.log(`🚗 ${uid}: activación quitada por "Quitar conductor" de un panel anterior.`);
      }
    }

    // Vehículo cambiado por otro camino (versión vieja, app modificada): pierde
    // la tarjeta de esa placa y la marca se recalcula (D-18, D-31). Sin
    // lecturas si no cambian el vehículo de la raíz ni `vehiculos`. Otra foto u
    // otro modelo: la aprobada vuelve a revisión.
    const vehiculo = (p) => JSON.stringify([p?.placa ?? null, p?.tipoVehiculo ?? null, p?.vehiculos ?? null,
      p?.fotoVehiculo ?? null, p?.vehiclePhotoUrl ?? null, p?.modeloVehiculo ?? null]);
    if (vehiculo(antes) !== vehiculo(despues)) {
      const { fotos, revisar } = await db.runTransaction(async (tx) => {
        const nada = { fotos: [], revisar: [] };
        // El perfil de ahora y no el del evento: pueden llegar en desorden y
        // el más viejo dejaría la marca de un vehículo que ya no usa.
        const [snap, perfil] = await tx.getAll(ref, db.collection("usuarios").doc(uid));
        if (!snap.exists || !perfil.exists) return nada;
        const estado = snap.data();
        const actual = perfil.data();
        const perdidas = tarjetas.perdidasPorPerfil(antes, actual, estado, { uid, borrar: FieldValue.delete() }, FieldValue.serverTimestamp());
        if (perdidas) {
          tx.set(ref, perdidas.cambios, { merge: true });
          return { fotos: perdidas.borrar, revisar: perdidas.revisar };
        }
        const marca = tarjetas.tarjetaEnUso(actual, estado.tarjetas);
        if (marca !== (estado.tarjetaEnUso === true)) tx.set(ref, { tarjetaEnUso: marca }, { merge: true });
        return nada;
      });
      if (fotos.length) console.log(`🪪 ${uid}: tarjeta de propiedad perdida por un cambio del vehículo.`);
      await borrarFotosTarjeta("perfil", uid, fotos);
      if (revisar.length) {
        console.log(`🪪 ${uid} cambió la foto o el modelo: su vehículo vuelve a revisión.`);
        await avisarAdministradores(db, {
          ...identidad.aviso("vehiculo_por_revisar", { nombre: nombreDe(despues) }),
          type: "identidad_por_revisar",
          // Con la hora: el envío es el mismo que ya avisó al enviar la tarjeta.
          entidad: `${uid}_${Date.now()}`,
          extraData: { uid, rol: "conductor" },
        });
      }
    }

    const foto = identidad.fotoDePerfil(despues);
    if (identidad.fotoDePerfil(antes) === foto) return null;
    const cambios = await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      const c = identidad.cambioDeFoto(snap.exists ? snap.data() : null, foto);
      if (c) tx.set(ref, c, { merge: true });
      return c;
    });
    if (!cambios) return null;
    console.log(`🪪 ${uid} cambió la foto: identidad sin validar.`);
    if (cambios.envio === null) await borrarCarpetas("cambio_foto", uid);
    return null;
  }
);

/**
 * Copia la fecha de cada uid de `config/comision.pruebas` en
 * `conductores_estado/{uid}.pruebaDesde`, y la borra al quitarlo (D-18): la
 * app decide su fase sin leer la lista. Solo corre desde que se publica: la
 * primera vez hay que volver a guardar `pruebas` en la consola.
 */
exports.onConfigComisionEscrita = onDocumentWritten(
  { document: "config/comision", region: "us-central1" },
  async (event) => {
    const datos = (snap) => (snap && snap.exists ? snap.data() : null);
    const cambios = Object.entries(cambiosPruebas(datos(event.data.before), datos(event.data.after)));
    if (cambios.length === 0) return null;
    const db = getFirestore();
    // ponytail: un solo lote (500 escrituras); `pruebas` son unas pocas cuentas.
    const lote = db.batch();
    for (const [uid, fecha] of cambios) {
      lote.set(db.collection("conductores_estado").doc(uid), { pruebaDesde: fecha ?? FieldValue.delete() }, { merge: true });
    }
    await lote.commit();
    console.log(`🧪 pruebaDesde copiado a ${cambios.length} conductor(es): ${cambios.map(([uid]) => uid).join(", ")}.`);
    return null;
  }
);

/** Copia `sanciones_conductores/{uid}.bloqueadoHasta` en `pausadoHasta`. */
exports.onSancionCambiada = onDocumentWritten(
  { document: "sanciones_conductores/{uid}", region: "us-central1" },
  async (event) => {
    const hasta = (snap) => (snap.exists ? snap.get("bloqueadoHasta") ?? null : null);
    const despues = hasta(event.data.after);
    if (ms(hasta(event.data.before)) === ms(despues)) return null;
    await getFirestore()
      .collection("conductores_estado")
      .doc(event.params.uid)
      .set({ pausadoHasta: despues ?? FieldValue.delete() }, { merge: true });
    return null;
  }
);

/**
 * RF-65: quien deja de poder recibir (pausa, deshabilitado, identidad o foto
 * sin aprobar) sale del mapa del cliente y del reparto en ese momento, sin
 * esperar los 30 min de la presencia. Quedarse sin saldo no lo quita (RF-16).
 */
exports.onConductorEstadoCambiado = onDocumentWritten(
  { document: "conductores_estado/{uid}", region: "us-central1" },
  async (event) => {
    const uid = event.params.uid;
    const antes = event.data.before.exists ? event.data.before.data() : null;
    const despues = event.data.after.exists ? event.data.after.data() : null;
    const ahora = Date.now();
    const db = getFirestore();
    // Filtro barato antes de leer la configuración: casi todos los cambios
    // (cobros, recargas) no tocan el nivel de recibir.
    // `tarjetaEnUso` que deja de ser true también pasa: cuenta si la exigencia está encendida (004 D-20).
    const pierdeMarca = antes?.tarjetaEnUso === true && despues?.tarjetaEnUso !== true;
    if (!puedeRecibir(antes, ahora) || (puedeRecibir(despues, ahora) && !pierdeMarca)) return null;
    const config = await leerConfigComision(db);
    if (!pierdeRecibir(config, uid, antes, despues, ahora)) return null;
    await db.collection("conductores_conectados").doc(uid).delete();
    console.log(`📍 Presencia de ${uid} borrada: ya no puede recibir solicitudes.`);
    return null;
  }
);

// ---------------------------------------------------------------------------
// Saldo y entrada en vigor, del administrador (spec 001 RF-33, RF-41, RF-64).
// ---------------------------------------------------------------------------

/**
 * Suma o resta saldo con motivo obligatorio; el saldo no baja de $0 y el
 * movimiento guarda quién y cuándo (CA-38). `resolverRevision: true` cierra
 * la revisión (RF-13): quita `porRevisar` y suelta la carrera en revisión.
 */
exports.ajustarSaldo = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  (request) => asignacion.ajustarSaldo(getFirestore(), sesion(request), request.data || {})
);

/**
 * Entrada en vigor (RF-64): un solo instante, con la hora del servidor, que
 * no se cambia una vez escrito. Cuenta también como fin de la membresía.
 * Después quita la presencia de quien no cumple el nivel de recibir (D-9b,
 * RF-65): los validados siguen en el mapa sin reconectarse. Volver a llamarla
 * no mueve el instante y solo repite esa revisión (por si se cortó).
 */
exports.activarEntradaEnVigor = onCall(
  { region: "us-central1", timeoutSeconds: 120 },
  async (request) => {
    const uid = sesion(request);
    const db = getFirestore();
    await exigirAdmin(db, uid);
    const ref = db.collection("config").doc("comision");
    const yaActiva = await db.runTransaction(async (tx) => {
      if ((await tx.get(ref)).get("entradaEnVigor") != null) return true;
      tx.set(ref, { entradaEnVigor: FieldValue.serverTimestamp() }, { merge: true });
      return false;
    });
    const config = await leerConfigComision(db);
    const vigor = ms(config.entradaEnVigor);
    if (!yaActiva) console.log(`🚦 Entrada en vigor activada por ${uid}: ${new Date(vigor).toISOString()}`);
    return { yaActiva, entradaEnVigor: vigor, presenciasBorradas: await quitarPresenciasSinRecibir(db, config) };
  }
);

/**
 * Borra la presencia de quien no cumple el nivel de recibir con [config]
 * (`config/comision`): al activar la entrada en vigor y al encender la
 * exigencia de tarjeta (D-9b, RF-65; 004 D-20). Devuelve cuántas borró.
 */
async function quitarPresenciasSinRecibir(db, config) {
  const presencias = await db.collection("conductores_conectados").get();
  const uids = presencias.docs.map((d) => d.id);
  const estados = {};
  for (let i = 0; i < uids.length; i += MAX_OPS_POR_BATCH) {
    const docs = await db.getAll(
      ...uids.slice(i, i + MAX_OPS_POR_BATCH).map((id) => db.collection("conductores_estado").doc(id))
    );
    for (const doc of docs) estados[doc.id] = doc.exists ? doc.data() : null;
  }
  const quitar = new Set(presenciasAQuitar(uids, estados, Date.now(), config));
  const viejas = presencias.docs.filter((d) => quitar.has(d.id));
  await commitEnLotes(db, viejas, (batch, doc) => batch.delete(doc.ref));
  console.log(`📍 ${viejas.length} presencia(s) sin el nivel de recibir borradas.`);
  return viejas.length;
}

/**
 * "Terminar membresías" (D-19, RF-72): registra `config/comision.finMembresia`
 * con la hora del servidor, una sola vez y sin deshacerse. Con la entrada en
 * vigor ya terminó con ella y no escribe nada. Devuelve el instante en ms.
 */
exports.terminarMembresias = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  async (request) => {
    const uid = sesion(request);
    const db = getFirestore();
    await exigirAdmin(db, uid);
    const ref = db.collection("config").doc("comision");
    const decision = await db.runTransaction(async (tx) => {
      const d = decidirFinMembresia((await tx.get(ref)).data() || null);
      if (d.escribir) tx.set(ref, { finMembresia: FieldValue.serverTimestamp() }, { merge: true });
      return d;
    });
    if (!decision.escribir) return decision;
    const finMembresia = ms((await ref.get()).get("finMembresia"));
    console.log(`🏁 Fin de la membresía registrado por ${uid}: ${new Date(finMembresia).toISOString()}`);
    return { yaTerminada: false, finMembresia };
  }
);

// ---------------------------------------------------------------------------
// Identidad del cliente y activación del conductor (spec 004 RF-1 a RF-3,
// RF-33, RF-35, RF-36). Las decisiones son las de `registro_conductor.js`.
// ---------------------------------------------------------------------------

/**
 * La llave `config/clientes.exigirIdentidad` (RF-2, D-3), con quién y cuándo.
 * Un solo `set`: no depende de lo que había, así que no necesita transacción.
 */
exports.cambiarExigenciaClientes = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  async (request) => {
    const uid = sesion(request);
    const encender = request.data?.encender;
    if (typeof encender !== "boolean") throw new HttpsError("invalid-argument", "Falta encender.");
    const db = getFirestore();
    await exigirAdmin(db, uid);
    await db.collection("config").doc("clientes").set({
      exigirIdentidad: encender,
      cambiadoPor: uid,
      cambiadoEn: FieldValue.serverTimestamp(),
    });
    console.log(`🪪 Exigencia de identidad a clientes ${encender ? "encendida" : "apagada"} por ${uid}.`);
    return { exigirIdentidad: encender };
  }
);

/**
 * "Exigir tarjeta de propiedad" (004 D-20): `config/comision.exigirTarjeta`
 * con quién y cuándo, con `merge` (el resto de la configuración no cambia).
 * Al encenderla con la entrada en vigor ya puesta, quita en el acto la
 * presencia de quien ya no puede recibir. `onConfigComisionEscrita` la ignora.
 */
exports.cambiarExigenciaTarjeta = onCall(
  { region: "us-central1", timeoutSeconds: 120 },
  async (request) => {
    const uid = sesion(request);
    const encender = request.data?.encender;
    if (typeof encender !== "boolean") throw new HttpsError("invalid-argument", "Falta encender.");
    const db = getFirestore();
    await exigirAdmin(db, uid);
    await db.collection("config").doc("comision").set({
      exigirTarjeta: encender,
      exigirTarjetaPor: uid,
      exigirTarjetaEn: FieldValue.serverTimestamp(),
    }, { merge: true });
    console.log(`🪪 Exigencia de tarjeta de propiedad ${encender ? "encendida" : "apagada"} por ${uid}.`);
    const config = encender ? await leerConfigComision(db) : null;
    const vigor = ms(config && config.entradaEnVigor);
    const presenciasBorradas = vigor != null && vigor <= Date.now() ? await quitarPresenciasSinRecibir(db, config) : 0;
    return { exigirTarjeta: encender, presenciasBorradas };
  }
);

/**
 * "Quitar conductor" (RF-35, D-10): en una transacción, el perfil con los
 * mismos valores que escribía la app y, si había, sin activación ni registro
 * pendiente. No toca la identidad. Sin perfil falla sin cambiar nada.
 */
exports.quitarConductor = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  async (request) => {
    const adminUid = sesion(request);
    const db = getFirestore();
    await exigirAdmin(db, adminUid);
    const uid = asignacion.idDe(request.data?.uid, "el conductor");
    const perfilRef = db.collection("usuarios").doc(uid);
    const ref = db.collection("conductores_estado").doc(uid);
    await db.runTransaction(async (tx) => {
      const [perfil, estado] = await tx.getAll(perfilRef, ref);
      if (!perfil.exists) throw new HttpsError("not-found", "La cuenta no existe.");
      tx.update(perfilRef, {
        rol: "cliente",
        tipoUsuario: "cliente",
        solicitudConductor: false,
        membresia: "",
        servicioActivo: false,
        updatedAt: FieldValue.serverTimestamp(),
      });
      const c = registro.quitarActivacion(estado.data(),
        { origen: "quitar_conductor", por: adminUid, borrar: FieldValue.delete() }, FieldValue.serverTimestamp());
      if (c) tx.set(ref, c, { merge: true });
    });
    // Sin aprobación ni tarjetas: para volver necesita otro registro con tarjeta (D-32).
    await borrarFotosTarjeta("quitar_conductor", uid, [tarjetas.carpetaTarjetas(uid)]);
    console.log(`🚗 ${uid}: conductor quitado por ${adminUid}.`);
    return { ok: true };
  }
);

/**
 * Decisión sobre un registro de conductor sin fotos (RF-33, D-9). Rechazar
 * pone `usuarios.solicitudConductor` en false en la misma transacción. Avisa
 * al usuario.
 */
exports.registroDecidir = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  (request) => conCodigo(async () => {
    const adminUid = sesion(request);
    const datos = request.data || {};
    const db = getFirestore();
    await exigirAdmin(db, adminUid);
    const uid = asignacion.idDe(datos.uid, "el conductor");
    const ref = db.collection("conductores_estado").doc(uid);
    const perfilRef = db.collection("usuarios").doc(uid);
    const aprobado = datos.decision === "aprobar";
    const porVehiculo = !aprobado && datos.parte === "vehiculo";
    const r = await db.runTransaction(async (tx) => {
      const [estado, perfil] = await tx.getAll(ref, perfilRef);
      const ahora = FieldValue.serverTimestamp();
      if (aprobado || porVehiculo) {
        tarjetas.exigirVisto(perfil.data(), estado.get("registro")?.tarjeta ?? perfil.get("tipoVehiculo"), datos.vehiculoVisto);
      }
      const res = registro.decidirRegistro(estado.data(), { decision: datos.decision, motivo: datos.motivo, por: adminUid }, ahora);
      // La tarjeta del registro: aprobada solo si la revisión la mostró (D-19).
      const tarjeta = tarjetas.porDecisionDeRegistro(estado.data(), perfil.data(), {
        uid, aprobado, rechazado: !aprobado && !porVehiculo, porTarjeta: datos.parte === "tarjeta", tarjetaVista: datos.tarjetaVista ?? null, visto: datos.vehiculoVisto ?? null, motivo: datos.motivo, por: adminUid,
        borrar: FieldValue.delete(),
      }, ahora);
      tx.set(ref, { ...res.cambios, ...(tarjeta ? tarjeta.cambios : {}) }, { merge: true });
      tx.set(ref.collection("decisiones").doc(), res.decision);
      if (tarjeta && tarjeta.decision) tx.set(ref.collection("decisiones").doc(), tarjeta.decision);
      const vacio = porVehiculo ? registro.vaciarVehiculo(estado.data(), perfil.data()) : null;
      if (res.perfil && perfil.exists) tx.update(perfilRef, { ...res.perfil, ...(vacio ? vacio.cambios : {}) });
      return {
        fotoVehiculo: vacio ? vacio.foto : null,
        token: perfil.get("fcmToken") || null,
        fotos: tarjeta ? tarjeta.borrar : [],
        antes: estado.data(),
        despues: { ...estado.data(), ...res.cambios, ...(tarjeta ? tarjeta.cambios : {}) },
      };
    });
    await borrarFotosTarjeta("registro", uid, r.fotos);
    await borrarFotoVehiculo(uid, r.fotoVehiculo);
    console.log(`🚗 Registro de ${uid}: ${datos.decision} por ${adminUid} (tarjeta vista ${datos.tarjetaVista ?? "-"}).`);
    const config = aprobado ? await leerConfigComision(db).catch(() => null) : null;
    const tipo = aprobado ? "identidad_registro_aprobado" : "identidad_registro_rechazado";
    const faltaTarjeta = aprobado && tarjetas.faltaTarjeta(config, r.antes, r.despues);
    await avisarConductor(db, uid, avisoIdentidad(uid, tipo, { previa: !modoNuevo(config, uid, Date.now()), faltaTarjeta, ...(aprobado ? {} : { motivo: datos.motivo }) }), { token: r.token });
    return { ok: true };
  })
);

// ---------------------------------------------------------------------------
// Recargas de saldo para comisiones de carreras con Wompi (spec 001 RF-24 a
// RF-30, RF-47 a RF-54, RF-61, RF-62). El servidor crea la referencia y la
// firma; la app solo abre el enlace en el navegador. Se acredita una sola
// vez por referencia, después de verificar la firma del evento y consultar
// la transacción con la llave privada; nunca por la dirección de regreso.
// ---------------------------------------------------------------------------

const urlFuncion = (nombre) =>
  `https://us-central1-${process.env.GCLOUD_PROJECT}.cloudfunctions.net/${nombre}`;

/**
 * Aplica la transacción [t] (consultada a Wompi con la llave privada) a su
 * recarga `recargas/{t.reference}`, en una transacción de Firestore: guarda
 * su estado en `transacciones`, y acredita (RF-25, RF-26), marca (RF-26,
 * RF-29, RF-30, RF-54) o cambia el estado según `wompi.resolverTransaccion`.
 * Avisa al conductor si se acreditó (CA-36).
 */
async function procesarTransaccion(db, t) {
  if (!t || typeof t.reference !== "string" || !t.reference || t.reference.includes("/")) return null;
  if (!wompi.idTransaccionValido(t.id)) return null;
  const recRef = db.collection("recargas").doc(t.reference);
  const r = await db.runTransaction(async (tx) => {
    const rec = await tx.get(recRef);
    if (!rec.exists) return null;
    const recarga = rec.data();
    const estadoRef = db.collection("conductores_estado").doc(recarga.conductorId);
    const [estado, perfil] = await tx.getAll(estadoRef, db.collection("usuarios").doc(recarga.conductorId));
    const decision = wompi.resolverTransaccion(recarga, t, { cuentaEliminada: !perfil.exists });

    const cambios = { transacciones: { [t.id]: String(t.status || "") } };
    if (decision.estado) cambios.estado = decision.estado;
    if (decision.accion === "marcar") cambios.marcas = FieldValue.arrayUnion(decision.motivo);

    let saldo = null;
    if (decision.accion === "acreditar") {
      const a = acreditarRecarga(estado.data(), {
        referencia: t.reference,
        saldo: recarga.saldo,
        bono: recarga.bono || 0,
      });
      for (const { id, ...mov } of a.movimientos) {
        tx.create(estadoRef.collection("movimientos").doc(id), { ...mov, creadoEn: FieldValue.serverTimestamp() });
      }
      tx.set(estadoRef, { saldo: a.saldo }, { merge: true });
      saldo = a.saldo;
      Object.assign(cambios, {
        estado: "aprobada",
        transaccionAcreditada: t.id,
        acreditadoEn: FieldValue.serverTimestamp(),
      });
      if (decision.marcas.length) cambios.marcas = FieldValue.arrayUnion(...decision.marcas);
    }
    tx.set(recRef, cambios, { merge: true });
    return { ...decision, conductorId: recarga.conductorId, saldo, token: perfil.get("fcmToken") || null };
  });
  if (!r) {
    console.warn(`Wompi: transacción ${t.id} con referencia desconocida ${t.reference}.`);
    return null;
  }
  if (r.accion === "marcar") {
    console.warn(`⚠️ Recarga ${t.reference} marcada (${r.motivo}) por la transacción ${t.id}.`);
  }
  if (r.accion === "acreditar") {
    console.log(`💳 Recarga ${t.reference} acreditada a ${r.conductorId} (tx ${t.id}).`);
    await avisarConductor(db, r.conductorId, {
      title: "Abono acreditado",
      body: `Tu saldo para comisiones de carreras es $${r.saldo.toLocaleString("es-CO")}.`,
      type: "recarga_acreditada",
      entidad: t.reference,
      extraData: { referencia: t.reference },
    }, { token: r.token });
  }
  return r;
}

/** Desglose de las cinco recargas con la tarifa del servidor (RF-24, RF-61, RF-62). */
exports.cotizarRecargas = onCall(
  { region: "us-central1", timeoutSeconds: 10 },
  async (request) => {
    sesion(request);
    try {
      return { recargas: wompi.cotizar(await leerConfigComision(getFirestore())) };
    } catch (e) {
      throw new HttpsError(e.code || "internal", e.message);
    }
  }
);

/**
 * Crea `recargas/{referencia}` y devuelve el enlace del Web Checkout, que
 * vence en 1 h (RF-47, RF-48). Solo en el modo nuevo (antes, `fase_previa`:
 * RF-70) y un conductor activado y no deshabilitado (RF-54). El monto y la firma los pone el servidor: la app solo elige
 * cuál de las cinco recargas (CA-39).
 */
exports.crearRecarga = onCall(
  {
    region: "us-central1",
    timeoutSeconds: 15,
    secrets: [wompiPublicKey, wompiIntegritySecret],
  },
  async (request) => {
    const uid = sesion(request);
    const db = getFirestore();
    const [estado, perfil, config] = await Promise.all([
      db.collection("conductores_estado").doc(uid).get(),
      db.collection("usuarios").doc(uid).get(),
      leerConfigComision(db),
    ]);
    const permiso = wompi.puedeRecargar(estado.data(), perfil.data(), config, uid, Date.now());
    if (!permiso.ok) {
      const mensaje = permiso.motivo === "fase_previa"
        ? "Los abonos todavía no están disponibles."
        : "Tu cuenta todavía no puede hacer abonos.";
      throw new HttpsError("failed-precondition", mensaje, { motivo: permiso.motivo });
    }
    let datos;
    try {
      datos = wompi.nuevaRecarga({ conductorId: uid, saldo: request.data?.saldo, config });
    } catch (e) {
      throw new HttpsError(e.code || "invalid-argument", e.message);
    }
    const referencia = randomUUID();
    const expiraEn = new Date(Date.now() + 60 * 60 * 1000);
    await db.collection("recargas").doc(referencia).create({
      ...datos,
      creadoEn: FieldValue.serverTimestamp(),
      expiraEn: Timestamp.fromDate(expiraEn),
      acreditadoEn: null,
    });
    const url = wompi.urlCheckout({
      llavePublica: wompiPublicKey.value(),
      secretoIntegridad: wompiIntegritySecret.value(),
      referencia,
      montoCentavos: datos.montoCentavos,
      moneda: datos.moneda,
      redirectUrl: urlFuncion("wompiRegreso"),
      expiraEn,
    });
    console.log(`💳 Recarga ${referencia} de ${uid}: saldo ${datos.saldo}, paga ${datos.montoPagar}.`);
    return { referencia, url, saldo: datos.saldo, bono: datos.bono, montoPagar: datos.montoPagar };
  }
);

/**
 * URL de eventos del panel de Wompi (RF-49). Firma inválida: no cambia nada
 * y queda en el registro. Responde 200 salvo error interno (entonces Wompi
 * reintenta: 30 min, 3 h y 24 h); lo que se pierda lo recupera
 * `tareasCada30Min` (RF-51).
 */
exports.wompiEventos = onRequest(
  {
    region: "us-central1",
    timeoutSeconds: 30,
    secrets: [wompiEventsSecret, wompiPrivateKey],
  },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).send("método no permitido");
      return;
    }
    const body = req.body;
    if (!wompi.verificarEvento(body, wompiEventsSecret.value())) {
      console.warn(`⚠️ Evento de Wompi con firma inválida (ip ${req.ip}, evento ${body && body.event}).`);
      res.status(200).send("ok");
      return;
    }
    const id = body.data && body.data.transaction && body.data.transaction.id;
    if (body.event !== "transaction.updated" || !wompi.idTransaccionValido(id)) {
      res.status(200).send("ok");
      return;
    }
    try {
      const t = await wompi.consultarTransaccion(wompiPrivateKey.value(), id);
      await procesarTransaccion(getFirestore(), t);
      res.status(200).send("ok");
    } catch (err) {
      console.error(`❌ Evento de Wompi ${id}: ${err.message}`);
      // 404: la transacción no es de este ambiente; reintentar no sirve.
      res.status(err.status === 404 ? 200 : 500).send(err.status === 404 ? "ok" : "error");
    }
  }
);

const PAGINA_REGRESO = `<!DOCTYPE html>
<html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Ride</title>
<style>body{font-family:system-ui,sans-serif;background:#101418;color:#F2F3F5;margin:0;
min-height:100vh;display:flex;align-items:center;justify-content:center;text-align:center}
main{max-width:360px;padding:24px}h1{font-weight:800;font-size:22px}p{line-height:1.5;color:#C9CED6}</style>
</head><body><main><h1>Vuelve a Ride</h1>
<p>Ya puedes cerrar esta página y volver a la app. Allí verás el estado de tu abono a comisiones
para comisiones de carreras.</p></main></body></html>`;

/**
 * Dirección de regreso del Web Checkout (RF-50). Si llega `?id=`, procesa esa
 * transacción igual que un evento, consultándola a Wompi: nunca acredita por
 * el regreso en sí. Siempre muestra "Vuelve a Ride", sin decir el resultado.
 */
exports.wompiRegreso = onRequest(
  { region: "us-central1", timeoutSeconds: 30, secrets: [wompiPrivateKey] },
  async (req, res) => {
    const id = req.query && req.query.id;
    if (wompi.idTransaccionValido(id)) {
      try {
        const t = await wompi.consultarTransaccion(wompiPrivateKey.value(), id);
        await procesarTransaccion(getFirestore(), t);
      } catch (err) {
        console.error(`❌ Regreso de Wompi ${id}: ${err.message}`);
      }
    }
    res.set("Cache-Control", "no-store").status(200).type("html").send(PAGINA_REGRESO);
  }
);

// ---------------------------------------------------------------------------
// Validación de identidad del conductor (spec 002 RF-8, RF-13, RF-18 a RF-24,
// RF-37 a RF-39). Las transiciones son las de `identidad.js`; aquí, Storage,
// las transacciones y los avisos. Ni los avisos ni los registros llevan
// capturas, rutas ni enlaces (RF-39).
// ---------------------------------------------------------------------------

const MENSAJES_IDENTIDAD = {
  argumento: "Faltan datos o no son válidos.",
  sin_autorizacion: "Primero autoriza el uso de tus fotos.",
  bloqueada: "Escríbenos por el chat de soporte para continuar.",
  ya_validada: "Tu identidad ya está validada.",
  en_revision: "Ya tienes fotos en revisión.",
  ya_resuelto: "Otro administrador ya resolvió esta revisión.",
  foto_cambio: "La persona cambió su foto de perfil: esta revisión ya no vale.",
  no_bloqueada: "Esta persona no está bloqueada.",
  incompleto: "Faltan fotos. Tómalas de nuevo.",
  sin_foto: "Sube una foto de perfil tomada con la app antes de validar.",
  no_validable: "Solo una cuenta de cliente o de conductor puede validar su identidad.",
  tarjeta_en_revision: "Ya hay una tarjeta en revisión para este vehículo.",
  sin_tarjeta: "Toma las dos fotos de la tarjeta de propiedad.",
  sin_vehiculo: "Registra primero el vehículo.",
  vehiculo_incompleto: "Completa la foto y el modelo de este vehículo en Mis vehículos antes de enviar su tarjeta.",
  placa_repetida: "Esa placa ya es de tu otro vehículo. Cada vehículo lleva su propia tarjeta de propiedad.",
  vehiculo_cambiado: "El conductor cambió la foto o el modelo del vehículo. Ábrelo de nuevo para revisarlo.",
  tarjeta_cambiada: "Tu tarjeta de propiedad cambió. Toma las fotos de nuevo.",
};

/** Ejecuta [fn] y pasa los errores con `codigo` de `identidad.js` a la app. */
async function conCodigo(fn) {
  try {
    return await fn();
  } catch (e) {
    if (!e.codigo) throw e;
    const tipo = e.codigo === "argumento" ? "invalid-argument" : "failed-precondition";
    throw new HttpsError(tipo, MENSAJES_IDENTIDAD[e.codigo] || e.codigo, { motivo: e.codigo });
  }
}

/** [accion] solo va al registro; al eliminar la cuenta se borra además la foto aprobada. */
async function borrarCarpetas(accion, uid) {
  const bucket = getStorage().bucket();
  const carpetas = identidad.carpetasABorrar(uid, { conFotoAprobada: accion === "cuenta_eliminada" });
  await Promise.all(carpetas.map((prefix) => bucket.deleteFiles({ prefix }).catch((err) =>
    console.error(`❌ No se pudieron borrar archivos de identidad de ${uid} (${accion}): ${err.message}`))));
}

/** Borra [carpetas] de tarjetas de [uid] (004 D-26); un fallo solo queda en el registro. */
async function borrarFotosTarjeta(accion, uid, carpetas) {
  if (!carpetas || carpetas.length === 0) return;
  const bucket = getStorage().bucket();
  await Promise.all(carpetas.map((prefix) => bucket.deleteFiles({ prefix }).catch((err) =>
    console.error(`❌ No se pudieron borrar fotos de tarjetas de ${uid} (${accion}): ${err.message}`))));
}

/** Borra la foto del vehículo [url] si está en la carpeta de [uid]; un fallo solo queda en el registro. */
async function borrarFotoVehiculo(uid, url) {
  const ruta = identidad.rutaEnStorage(url, uid);
  if (!ruta) return;
  await getStorage().bucket().file(ruta).delete().catch((err) =>
    console.error(`❌ No se pudo borrar la foto del vehículo de ${uid}: ${err.message}`));
}

/**
 * Push al conductor [uid] con [mensaje] (`title`, `body`, `type`, `entidad`,
 * `extraData` de `buildFcmMessage`). [token]: el de su perfil si ya se leyó
 * (`null` = no tiene); sin él, se lee. Un fallo solo queda en el registro.
 */
async function avisarConductor(db, uid, mensaje, { token } = {}) {
  const t = token !== undefined ? token : await getConductorFcmToken(db, uid);
  if (!t) return;
  try {
    await getMessaging().send(buildFcmMessage({ token: t, ...mensaje }));
  } catch (err) {
    console.error(`❌ Aviso ${mensaje.type} a ${uid}: ${err.message}`);
  }
}

const nombreDe = (perfil) => [perfil?.nombre, perfil?.apellido].filter(Boolean).join(" ");

const avisoIdentidad = (uid, tipo, datos) => ({ ...identidad.aviso(tipo, datos), type: tipo, entidad: uid });

/** RF-8: autorización expresa, con la versión del texto y la hora del servidor; sin casilla de mayoría (004 D-34). */
exports.identidadAutorizar = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  (request) => conCodigo(async () => {
    const uid = sesion(request);
    const cambios = identidad.autorizar(request.data?.version, FieldValue.serverTimestamp());
    const db = getFirestore();
    identidad.revisarRolValidable((await db.collection("usuarios").doc(uid).get()).data());
    await db.collection("conductores_estado").doc(uid).set(cambios, { merge: true });
    return { ok: true };
  })
);

/**
 * RF-13, RF-24: la app ya subió `1.jpg`, `2.jpg` y `3.jpg` a
 * `validaciones/{uid}/{envioId}/`. Comprueba que estén, copia la foto de
 * perfil como `referencia.jpg` y deja "En revisión" en una transacción: el
 * mismo `envioId` dos veces o desde dos teléfonos deja un solo envío.
 * Cliente o conductor (004 RF-11); los dos avisan a los administradores
 * (004 RF-18).
 */
exports.identidadEnviar = onCall(
  { region: "us-central1", timeoutSeconds: 30 },
  (request) => conCodigo(async () => {
    const uid = sesion(request);
    const envioId = request.data?.envioId;
    const db = getFirestore();
    const bucket = getStorage().bucket();
    const rutas = identidad.rutasEnvio(uid, envioId);
    const ref = db.collection("conductores_estado").doc(uid);
    const [perfilSnap, previo] = await Promise.all([db.collection("usuarios").doc(uid).get(), ref.get()]);
    const perfil = perfilSnap.data();
    const rol = identidad.revisarRolValidable(perfil);
    const foto = identidad.fotoDePerfil(perfil);
    // Antes de tocar Storage: id válido, autorización, sin bloqueo ni otro envío.
    if (identidad.enviar(previo.data(), { envioId, ...rutas, fotoPerfil: foto, rol }, null) === null) return { ok: true };
    const origen = identidad.rutaEnStorage(foto, uid);
    if (!origen) throw fallo("sin_foto");

    const [archivos] = await bucket.getFiles({ prefix: `validaciones/${uid}/` });
    const nombres = archivos.map((f) => f.name);
    identidad.revisarCapturas(rutas.capturas, nombres);
    await bucket.file(origen).copy(bucket.file(rutas.referencia));

    const cambios = await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      const c = identidad.enviar(snap.data(), { envioId, ...rutas, fotoPerfil: foto, rol }, FieldValue.serverTimestamp());
      if (c) tx.set(ref, c, { merge: true });
      return c;
    });
    if (!cambios) return { ok: true };

    await Promise.all(identidad.sobrantes(uid, envioId, nombres).map((n) => bucket.file(n).delete().catch(() => null)));
    console.log(`🪪 ${uid} (${rol}) envió su identidad a revisión (${envioId}).`);

    await avisarAdministradores(db, {
      ...identidad.aviso("identidad_por_revisar", { nombre: nombreDe(perfil), rol }),
      type: "identidad_por_revisar",
      entidad: uid,
      extraData: { uid, rol },
    });
    return { ok: true };
  })
);

/** RF-37: sin autorización, sin envío y sin capturas; no quita un bloqueo. */
exports.identidadRetirarAutorizacion = onCall(
  { region: "us-central1", timeoutSeconds: 30 },
  (request) => conCodigo(async () => {
    const uid = sesion(request);
    const db = getFirestore();
    const ref = db.collection("conductores_estado").doc(uid);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      tx.set(ref, identidad.retirarAutorizacion(snap.data()), { merge: true });
    });
    await borrarCarpetas("retirar", uid);
    return { ok: true };
  })
);

/**
 * RF-18 a RF-24, RF-38: decide el `envioId` que vio el administrador. Al
 * aprobar copia `referencia.jpg` (la foto que comparó) a `fotos_aprobadas/`
 * con un token de descarga y valida; activa solo con el registro de conductor
 * (`registroPorDecidir`, 004 D-7). Devuelve el rol al decidir y si quedó activado (D-16): la app
 * lo compara con el `rolVisto`. Después borra las capturas.
 */
exports.identidadDecidir = onCall(
  { region: "us-central1", timeoutSeconds: 30 },
  (request) => conCodigo(async () => {
    const adminUid = sesion(request);
    const datos = request.data || {};
    const conductorId = asignacion.idDe(datos.conductorId, "el conductor");
    const db = getFirestore();
    await exigirAdmin(db, adminUid);
    const ref = db.collection("conductores_estado").doc(conductorId);
    const perfilRef = db.collection("usuarios").doc(conductorId);
    const sancionRef = db.collection("sanciones_conductores").doc(conductorId);
    const decidir = (estado, perfil, sancion, foto, ahora) => identidad.decidir(
      estado,
      { envioId: datos.envioId, decision: datos.decision, tipo: datos.tipo, motivo: datos.motivo, separado: datos.separado, foto, por: adminUid, perfil, sancion },
      ahora,
    );

    let foto = null;
    if (datos.decision === "aprobar") {
      const previo = (await ref.get()).data();
      const path = identidad.rutaAprobada(conductorId, datos.envioId);
      // Revisa antes de copiar (la transacción lo repite con la URL real).
      decidir(previo, null, null, { url: "-", path }, null);
      const bucket = getStorage().bucket();
      const origen = bucket.file(previo.envio.referencia);
      const [meta] = await origen.getMetadata();
      const token = randomUUID();
      await origen.copy(bucket.file(path), {
        contentType: meta.contentType,
        metadata: { firebaseStorageDownloadTokens: token },
      });
      foto = { url: identidad.urlDescarga(bucket.name, path, token), path };
    }

    let r;
    try {
      r = await db.runTransaction(async (tx) => {
        const [estado, perfil, sancion] = await tx.getAll(ref, perfilRef, sancionRef);
        const previo = estado.data();
        const p = perfil.data() || {};
        const ahora = FieldValue.serverTimestamp();
        const res = decidir(previo, p, sancion.data(), foto, ahora);
        // La tarjeta del registro (D-19, D-29): al aprobar y al rechazar el
        // registro "por los datos"; un rechazo de las fotos la deja como está.
        const aprobada = datos.decision === "aprobar";
        const registroAprobado = aprobada && res.activado && previo.activadoEn == null;
        // Con el registro pendiente (respuesta 34) la tarjeta sigue con él.
        const tarjeta = (aprobada && !res.registroPendiente) || res.rechazaRegistro
          ? tarjetas.porDecisionDeRegistro(previo, p, {
            uid: conductorId,
            aprobado: registroAprobado,
            rechazado: res.rechazaRegistro,
            tarjetaVista: datos.tarjetaVista ?? null,
            motivo: datos.motivo,
            por: adminUid,
            borrar: FieldValue.delete(),
          }, ahora)
          : null;
        tx.set(ref, { ...res.cambios, ...(tarjeta ? tarjeta.cambios : {}) }, { merge: true });
        tx.set(ref.collection("decisiones").doc(), res.decision);
        if (tarjeta && tarjeta.decision) tx.set(ref.collection("decisiones").doc(), tarjeta.decision);
        if (res.perfil && perfil.exists) tx.update(perfilRef, res.perfil);
        return {
          ...res,
          token: perfil.get("fcmToken") || null,
          fotosTarjeta: tarjeta ? tarjeta.borrar : [],
          registroAprobado,
          antes: previo,
          despues: { ...previo, ...res.cambios, ...(tarjeta ? tarjeta.cambios : {}) },
        };
      });
    } catch (e) {
      // Otro administrador decidió primero: la copia sobra, salvo que sea la suya.
      if (foto && (await ref.get()).get("fotoAprobadaPath") !== foto.path) {
        await getStorage().bucket().file(foto.path).delete().catch(() => null);
      }
      throw e;
    }

    await borrarCarpetas(datos.decision, conductorId);
    await borrarFotosTarjeta("identidad", conductorId, r.fotosTarjeta);
    console.log(`🪪 Identidad de ${conductorId}: ${datos.decision} por ${adminUid} → ${r.cambios.identidad} (rol ${r.rol}, visto ${datos.rolVisto ?? "-"}, activado ${r.activado}).`);
    const tipo = r.cambios.identidad === "validada" ? "identidad_aprobada" : "identidad_rechazada";
    const intentosRestantes = identidad.intentosRestantes(r.cambios);
    // Sin la configuración, fase previa: es la que rige hasta la entrada en vigor.
    const config = tipo === "identidad_aprobada" ? await leerConfigComision(db).catch(() => null) : null;
    const previa = !modoNuevo(config, conductorId, Date.now());
    // Registro aprobado con esta decisión, pero su tarjeta no quedó aprobada o la exigencia la pide ("Falta la tarjeta").
    const faltaTarjeta = tipo === "identidad_aprobada" && r.registroAprobado && tarjetas.faltaTarjeta(config, r.antes, r.despues);
    await avisarConductor(db, conductorId, avisoIdentidad(conductorId, tipo, { intentosRestantes, previa, rol: r.rol, activado: r.activado, faltaTarjeta, registroAprobado: r.registroAprobado, registroPendiente: r.registroPendiente }), { token: r.token });
    return { identidad: r.cambios.identidad, intentosRestantes, rol: r.rol, activado: r.activado, registroPendiente: r.registroPendiente === true };
  })
);

// ---------------------------------------------------------------------------
// Tarjeta de propiedad del vehículo (spec 004 RF-16, RF-33, RF-38 a RF-41;
// D-18 a D-32). Las transiciones son las de `tarjetas.js`.
// ---------------------------------------------------------------------------

/**
 * Envío de una tarjeta (D-23): "Ser conductor" (`registro`), vehículo nuevo
 * o placa cambiada (`vehiculo`, `enUso`) y tarjeta suelta (solo `tipo`). La
 * app ya subió `frente.jpg` y `reverso.jpg` a `tarjetas/{uid}/{envioId}/`.
 * Las marca como registradas (el barrido no las borra) y escribe perfil,
 * registro y tarjeta en una transacción; si falla, quita la marca. Después
 * borra las fotos de la aprobada anterior de ese tipo y, si va suelta,
 * avisa a los administradores (RF-18).
 */
exports.tarjetaEnviar = onCall(
  { region: "us-central1", timeoutSeconds: 30 },
  (request) => conCodigo(async () => {
    const uid = sesion(request);
    const d = request.data || {};
    const rutas = tarjetas.rutasTarjeta(uid, d.envioId);
    const opciones = {
      uid,
      envioId: d.envioId,
      tipo: d.tipo,
      registro: d.registro === true,
      vehiculo: d.vehiculo && typeof d.vehiculo === "object" ? d.vehiculo : null,
      enUso: d.enUso === true,
      borrar: FieldValue.delete(),
    };
    const db = getFirestore();
    const bucket = getStorage().bucket();
    const ref = db.collection("conductores_estado").doc(uid);
    const perfilRef = db.collection("usuarios").doc(uid);

    // Antes de tocar Storage: datos, rol y sin otra en revisión.
    const [perfilSnap, previo] = await Promise.all([perfilRef.get(), ref.get()]);
    const antes = tarjetas.envioTarjeta(previo.data(), perfilSnap.data(), opciones, null);
    if (antes === null) return { ok: true };
    // Reutiliza la tarjeta que ya tiene (respuesta 25): sin fotos que comprobar ni marcar.
    const fotos = antes.reutiliza ? [] : [bucket.file(rutas.frente), bucket.file(rutas.reverso)];
    const existen = await Promise.all(fotos.map((f) => f.exists()));
    if (!existen.every(([hay]) => hay)) throw fallo("sin_tarjeta");

    const marcar = (valor) => Promise.all(fotos.map((f) => f.setMetadata({ metadata: { registrado: valor } })));
    let r;
    try {
      await marcar(new Date().toISOString());
      r = await db.runTransaction(async (tx) => {
        const [perfil, estado] = await tx.getAll(perfilRef, ref);
        const res = tarjetas.envioTarjeta(estado.data(), perfil.data(), opciones, FieldValue.serverTimestamp());
        if (!res) return null;
        // La tarjeta que iba a reutilizar ya no está (decidida o borrada mientras tanto): sin fotos, no sigue.
        if (antes.reutiliza && !res.reutiliza) throw fallo("tarjeta_cambiada");
        tx.set(ref, res.estado, { merge: true });
        // `set` con merge: `update` reemplazaría `vehiculos` entero (y el otro tipo).
        if (res.perfil) tx.set(perfilRef, res.perfil, { merge: true });
        return res;
      });
    } catch (e) {
      // Sin la marca, el barrido las borra en ~1 h (D-25), salvo que otra llamada sí la haya guardado.
      await marcar(null).catch((err) => console.error(`❌ Quitando la marca de ${rutas.carpeta}: ${err.message}`));
      throw e;
    }
    if (!r || r.repetido) return { ok: true };
    await borrarFotosTarjeta("reemplazada", uid, r.borrar);
    console.log(`🪪 ${uid} envió la tarjeta de su ${d.tipo} (${d.envioId}${opciones.registro ? ", con el registro" : ""}${r.reutiliza ? ", reutilizada" : ""}).`);
    // Con el registro ya avisa `onSolicitudActivacionConductor`.
    if (!opciones.registro) {
      await avisarAdministradores(db, {
        ...identidad.aviso("tarjeta_por_revisar", { nombre: nombreDe(perfilSnap.data()) }),
        type: "identidad_por_revisar",
        // Por envío: el teléfono no la confunde con sus fotos ni con otra tarjeta.
        entidad: `${uid}_${d.envioId}`,
        extraData: { uid, rol: "conductor" },
      });
    }
    return { ok: true };
  })
);

/**
 * Decisión sobre una tarjeta suelta en revisión (RF-40, RF-41, CA-38): vale
 * la primera; rechazar exige motivo y borra sus fotos y, con `parte:
 * 'vehiculo'`, también la foto, el modelo y el color de ese vehículo. No toca
 * identidad, intentos, activación, el otro vehículo ni su tarjeta. Avisa al
 * usuario.
 */
exports.tarjetaDecidir = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  (request) => conCodigo(async () => {
    const adminUid = sesion(request);
    const d = request.data || {};
    const db = getFirestore();
    await exigirAdmin(db, adminUid);
    const uid = asignacion.idDe(d.uid, "el conductor");
    const ref = db.collection("conductores_estado").doc(uid);
    const perfilRef = db.collection("usuarios").doc(uid);
    const r = await db.runTransaction(async (tx) => {
      const [estado, perfil] = await tx.getAll(ref, perfilRef);
      const res = tarjetas.decidirTarjeta(estado.data(), perfil.data(), {
        uid, tipo: d.tipo, envioId: d.envioId, decision: d.decision, motivo: d.motivo, por: adminUid, borrar: FieldValue.delete(),
        // Rechazar por la tarjeta no depende de la foto ni del modelo.
        visto: d.decision === "aprobar" || d.parte === "vehiculo" ? d.vehiculoVisto ?? null : null,
      }, FieldValue.serverTimestamp());
      tx.set(ref, res.cambios, { merge: true });
      tx.set(ref.collection("decisiones").doc(), res.decision);
      const vacio = d.decision === "rechazar" && d.parte === "vehiculo" && perfil.exists
        ? registro.vaciarVehiculo(estado.data(), perfil.data(), d.tipo) : null;
      if (vacio && Object.keys(vacio.cambios).length) tx.update(perfilRef, vacio.cambios);
      return {
        ...res,
        fotoVehiculo: vacio ? vacio.foto : null,
        token: perfil.get("fcmToken") || null,
        activado: estado.get("activadoEn") != null,
      };
    });
    await borrarFotosTarjeta("decidir", uid, r.borrar);
    await borrarFotoVehiculo(uid, r.fotoVehiculo);
    console.log(`🪪 Tarjeta (${d.tipo}) de ${uid}: ${d.decision} por ${adminUid}.`);
    const aviso = { ...tarjetas.aviso(r.aviso, { activado: r.activado }), type: r.aviso, entidad: uid };
    await avisarConductor(db, uid, aviso, { token: r.token });
    return { ok: true };
  })
);

/** RF-22: desde soporte, 3 intentos nuevos; no aprueba. Queda registrado (RF-23). */
exports.identidadDesbloquear = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  (request) => conCodigo(async () => {
    const adminUid = sesion(request);
    const conductorId = asignacion.idDe(request.data?.conductorId, "el conductor");
    const db = getFirestore();
    await exigirAdmin(db, adminUid);
    const ref = db.collection("conductores_estado").doc(conductorId);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      tx.set(ref, identidad.desbloquear(snap.data()), { merge: true });
      tx.set(ref.collection("decisiones").doc(), {
        envioId: null, decision: "desbloquear", tipo: null, motivo: null, por: adminUid, en: FieldValue.serverTimestamp(),
      });
    });
    await avisarConductor(db, conductorId, avisoIdentidad(conductorId, "identidad_desbloqueada", {}));
    return { ok: true };
  })
);

/**
 * RF-37, RF-38: al eliminar la cuenta de Auth se borran capturas y foto
 * aprobada y se limpia el envío. Saldo, movimientos e intentos se conservan
 * (001 RF-39). Auth `onDelete` solo existe en la API v1.
 */
exports.onCuentaEliminada = functionsV1
  .region("us-central1")
  .auth.user()
  .onDelete(async (user) => {
    const db = getFirestore();
    const ref = db.collection("conductores_estado").doc(user.uid);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (snap.exists) tx.set(ref, identidad.cuentaEliminada(snap.data(), { borrar: FieldValue.delete() }), { merge: true });
    });
    await borrarCarpetas("cuenta_eliminada", user.uid);
    console.log(`🪪 Cuenta ${user.uid} eliminada: archivos de identidad borrados.`);
    return null;
  });
