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
const { onRequest, onCall, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const {
  claveNotificacion,
  buildFcmMessage,
  buildRetiroMessage,
} = require("./notificaciones");
const { diaYHoraColombia, resultadoNuevo } = require("./estadisticas");
const { unaVez, consumirCupo } = require("./limites");
const {
  RADIO_REPARTO_METROS,
  TIMEOUT_BUSQUEDA_MS,
  ANTICIPACION_PROGRAMADA_MS,
  debeRepartirDeNuevo,
  motivoDeVencimiento,
} = require("./busqueda");
const { calificacionNueva, acumular } = require("./calificaciones");
const { rolDe, esRegistroDeClienteCompletado } = require("./usuarios");
const { MAX_RECORDATORIOS, esConductor, enviaComprobante, textoRecordatorio } = require("./membresias");
const { canceladoPorConductor, registrarCancelacion } = require("./sanciones");
const { procesarPenalizacion, seConservaCancelada } = require("./penalizaciones");
const {
  etapa: etapaEnVivo,
  debeActualizar: debeActualizarEnVivo,
  contenido: contenidoEnVivo,
  mensaje: mensajeEnVivo,
  mensajeIos: mensajeIosEnVivo,
  VELOCIDAD_M_POR_MIN,
} = require("./llegada_en_vivo");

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

initializeApp();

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
 * Extrae el ID del conductor asignado desde el documento de la solicitud.
 */
function extractConductorId(data) {
  if (data.conductor && typeof data.conductor === "object") {
    const id = data.conductor.id || data.conductor.uid || data.conductor.conductorId;
    if (id) return id;
  }
  return data.conductorId || null;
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

exports.onSolicitudEstadoChangeConductor = onDocumentUpdated(
  {
    document: "solicitudes/{solicitudId}",
    region: "us-central1",
  },
  async (event) => {
    const beforeData = event.data.before.data();
    const afterData = event.data.after.data();
    if (!beforeData || !afterData) return null;

    const estadoAnterior = normalizeEstado(beforeData.estado || beforeData.status || "");
    const estadoNuevo = normalizeEstado(afterData.estado || afterData.status || "");
    if (estadoAnterior === estadoNuevo) return null;

    const mensaje = ESTADO_MENSAJES_CONDUCTOR[estadoNuevo];
    if (!mensaje) return null;

    const conductorId = extractConductorId(afterData);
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

    const message = buildFcmMessage({
      token: fcmToken,
      title: mensaje.title,
      body: mensaje.body,
      type: "trip_status_change",
      entidad: event.params.solicitudId,
      extraData: {
        solicitudId: event.params.solicitudId,
        estado: estadoNuevo,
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
exports.onMetodoPagoCambiado = onDocumentUpdated(
  {
    document: "solicitudes/{solicitudId}",
    region: "us-central1",
  },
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
exports.onSolicitudEstadoChange = onDocumentUpdated(
  {
    document: "solicitudes/{solicitudId}",
    region: "us-central1",
  },
  async (event) => {
    const beforeData = event.data.before.data();
    const afterData = event.data.after.data();

    if (!beforeData || !afterData) {
      console.log("Datos incompletos, saltando.");
      return null;
    }

    console.log("DEBUG: Datos del documento actual:", JSON.stringify(afterData));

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
 */
async function getAdminTokens(db) {
  const tokens = new Set();

  try {
    const adminsSnap = await db.collection("administradores").get();
    adminsSnap.forEach((d) => {
      const t = d.data().fcmToken;
      if (t) tokens.add(t);
    });
  } catch (err) {
    console.error("Error leyendo administradores:", err);
  }

  for (const rol of ["admin", "administrador"]) {
    try {
      const snap = await db
        .collection("usuarios")
        .where("rol", "==", rol)
        .get();
      snap.forEach((d) => {
        const t = d.data().fcmToken;
        if (t) tokens.add(t);
      });
    } catch (err) {
      console.error(`Error leyendo usuarios rol=${rol}:`, err);
    }
  }

  return [...tokens];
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

    return repartirSolicitud(event, data, "onNuevaSolicitudCreada");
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
    const ubicacionesPorUid = new Map();
    const uids = [...candidatos.keys()];
    for (let i = 0; i < uids.length; i += 100) {
      const refs = uids
        .slice(i, i + 100)
        .map((uid) => db.collection("conductores_conectados").doc(uid));
      try {
        const docs = await db.getAll(...refs);
        docs.forEach((doc) => {
          if (!doc.exists) return;
          const pos = extractLatLng((doc.data() || {}).ubicacion);
          if (pos) ubicacionesPorUid.set(doc.id, pos);
        });
      } catch (err) {
        console.error("Error leyendo conductores_conectados:", err);
      }
    }

    // Conductores en pausa por cancelaciones (`sanciones_conductores`): no se
    // les avisa mientras dure. Las reglas además les impiden aceptar.
    const enPausa = new Set();
    const ahoraMs = Date.now();
    for (let i = 0; i < uids.length; i += 100) {
      const refs = uids
        .slice(i, i + 100)
        .map((uid) => db.collection("sanciones_conductores").doc(uid));
      try {
        const docs = await db.getAll(...refs);
        docs.forEach((doc) => {
          const hasta = doc.exists ? doc.data().bloqueadoHasta : null;
          if (hasta && typeof hasta.toMillis === "function" && hasta.toMillis() > ahoraMs) {
            enPausa.add(doc.id);
          }
        });
      } catch (err) {
        console.error("Error leyendo sanciones_conductores:", err);
      }
    }

    const cercanos = [];
    for (const [uid, conductorData] of candidatos) {
      if (enPausa.has(uid)) continue;
      const tipoConductor = (conductorData.tipoVehiculo || "").toString().toLowerCase().trim();
      if (tipoVehiculoSolicitado && tipoConductor && tipoConductor !== tipoVehiculoSolicitado) {
        continue;
      }
      const ubicacion = ubicacionesPorUid.get(uid);
      if (!ubicacion || !conductorData.fcmToken) continue;

      const distancia = haversineMeters(pickup.lat, pickup.lng, ubicacion.lat, ubicacion.lng);
      // Mismo radio que la lista visible en la app del conductor.
      if (distancia <= RADIO_REPARTO_METROS) {
        cercanos.push({ uid, token: conductorData.fcmToken, distancia });
      }
    }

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
exports.onSolicitudDejaDeBuscar = onDocumentUpdated(
  {
    document: "solicitudes/{solicitudId}",
    region: "us-central1",
  },
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();
    if (!before || !after) return null;

    // Volver a repartir: un viaje programado que se activó o un cambio de
    // vehículo a mitad de búsqueda (los conductores del tipo nuevo nunca
    // recibieron el aviso). Va aquí y no en un trigger propio porque este ya
    // corre con cada escritura de la solicitud: uno más sumaría una invocación
    // por cada ubicación que escribe el conductor durante el viaje.
    if (
      debeRepartirDeNuevo(
        normalizeEstado(before.estado || before.status || ""),
        normalizeEstado(after.estado || after.status || ""),
        before,
        after
      )
    ) {
      return repartirSolicitud(event, after, "repartirDeNuevo");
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

exports.onConductorProximidadCliente = onDocumentUpdated(
  {
    document: "solicitudes/{solicitudId}",
    region: "us-central1",
  },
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
 * al llegar, "Tu conductor llegó" con el código; al subir, cancelar o quedar
 * sin respuesta, la quita. Ver `llegada_en_vivo.js`.
 */
exports.onLlegadaEnVivo = onDocumentUpdated(
  {
    document: "solicitudes/{solicitudId}",
    region: "us-central1",
  },
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();
    if (!before || !after) return null;

    const estadoDe = (d) => normalizeEstado(d.estado || d.status);
    const antes = etapaEnVivo(estadoDe(before));
    const ahora = etapaEnVivo(estadoDe(after));
    // Nunca estuvo en la recogida: nada que mostrar ni quitar.
    if (antes === "fin" && ahora === "fin") return null;
    const codigoDe = (d) => (d.verificacion && d.verificacion.codigo) || null;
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
    if (ahora === "llegando") {
      const pos = extractConductorPoint(after);
      const pickup = extractPickupPoint(after);
      if (!pos || !pickup) return null;
      // Chat, avisos y tokens también tocan la solicitud: sin GPS nuevo no hay
      // nada que medir y se ahorra la lectura de la transacción.
      const posAntes = antes === "llegando" ? extractConductorPoint(before) : null;
      if (posAntes && posAntes.lat === pos.lat && posAntes.lng === pos.lng) return null;
      const distancia = haversineMeters(pos.lat, pos.lng, pickup.lat, pickup.lng);
      const ms = Date.now();
      // En transacción: el GPS llega seguido y dos invocaciones a la vez
      // enviarían dos (mismo problema que el aviso de proximidad).
      let inicial;
      try {
        inicial = await db.runTransaction(async (tx) => {
          const snap = await tx.get(ref);
          const previo = snap.exists ? snap.data() : null;
          const movido = previo
            ? haversineMeters(previo.lat, previo.lng, pos.lat, pos.lng)
            : null;
          if (!debeActualizarEnVivo(previo, ms, movido)) return null;
          const distanciaInicial =
            previo && typeof previo.distanciaInicial === "number"
              ? previo.distanciaInicial
              : distancia;
          tx.set(ref, { at: ms, lat: pos.lat, lng: pos.lng, distanciaInicial });
          return distanciaInicial;
        });
      } catch (err) {
        console.error(`❌ Llegada en vivo: no se pudo reclamar el envío: ${err.message}`);
        return null;
      }
      if (inicial == null) return null;
      contenido = contenidoEnVivo({
        etapa: "llegando",
        distancia,
        distanciaInicial: inicial,
        conductor,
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
exports.onContraofertaCreada = onDocumentUpdated(
  {
    document: "solicitudes/{solicitudId}",
    region: "us-central1",
  },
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

    // Al registrarse ya queda `solicitudConductor: true`: sin mirar el
    // comprobante, al admin no le llegaba nada cuando por fin paga.
    const conComprobante = enviaComprobante(before, after);
    const eraSolicitud = before ? before.solicitudConductor === true : false;
    const pideActivar = !eraSolicitud && after.solicitudConductor === true;
    if (!conComprobante && !pideActivar) return null;

    const db = getFirestore();
    const tokens = await getAdminTokens(db);
    if (tokens.length === 0) return null;

    const nombre = (after.nombre || "Conductor").toString();
    const message = buildFcmMessage({
      tokens,
      title: conComprobante ? "Comprobante recibido" : "Nuevo conductor registrado",
      body: conComprobante
        ? `${nombre} envió el comprobante de su membresía, revisa.`
        : `${nombre} quiere activar el servicio, revisa.`,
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
    if (yaActiva || after.membresia !== "activa") return null;

    const fcmToken = after.fcmToken;
    if (!fcmToken) return null;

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
exports.onCalificacionRegistrada = onDocumentUpdated(
  {
    document: "solicitudes/{solicitudId}",
    region: "us-central1",
  },
  async (event) => {
    const beforeData = event.data.before.data();
    const afterData = event.data.after.data();
    if (!beforeData || !afterData) return null;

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
    const cutoff = Timestamp.fromMillis(ahora - TIMEOUT_BUSQUEDA_MS);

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

    // Las de "Avísame" tienen más margen: la consulta las trae desde los
    // 15 min, pero recién se cancelan a los 30.
    const vencidas = [];
    for (const doc of snap.docs) {
      const data = doc.data();
      const motivo = motivoDeVencimiento(data, data.createdAt.toMillis(), ahora);
      if (motivo) vencidas.push({ doc, motivo });
    }
    if (vencidas.length === 0) return null;
    const motivoDe = new Map(vencidas.map((v) => [v.doc.id, v.motivo]));

    try {
      await commitEnLotes(
        db,
        vencidas.map((v) => v.doc),
        (batch, doc) => {
          batch.update(doc.ref, {
            estado: "cancelado",
            cancelledAt: FieldValue.serverTimestamp(),
            cancelReason: motivoDe.get(doc.id),
          });
        }
      );
      console.log(
        `🛑 ${vencidas.length} solicitud(es) 'buscando' canceladas por inactividad.`
      );
    } catch (err) {
      console.error("❌ Error cancelando solicitudes vencidas:", err.message);
      return null;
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

// Corte server-side de membresías de conductor vencidas. Antes de esto, el
// único mecanismo era un Timer en InicioConductorView.dart que solo corre si
// el conductor tiene la app abierta: si el proceso muere en background (común
// en gama baja), `membresia` quedaba en 'activa' indefinidamente y
// `aceptarSolicitud()` no revalidaba vencimiento, dejando aceptar viajes gratis.
// Mismos campos que revoca el admin manualmente (`admin_home_screen.dart`) y
// que el propio corte local (`_expirarMembresia` en InicioConductorView.dart),
// para que cualquiera de los tres caminos deje al conductor en el mismo estado.
exports.expirarMembresiasVencidas = onSchedule(
  {
    schedule: "every 30 minutes",
    region: "us-central1",
    timeoutSeconds: 60,
  },
  async () => {
    const db = getFirestore();
    const ahora = Timestamp.now();

    let snap;
    try {
      snap = await db
        .collection("usuarios")
        .where("membresia", "==", "activa")
        .where("membresiaVence", "<=", ahora)
        .get();
    } catch (err) {
      console.error(
        "❌ Error consultando membresías vencidas:",
        err.message
      );
      return null;
    }

    if (snap.empty) return null;

    try {
      await commitEnLotes(db, snap.docs, (batch, doc) => {
        batch.update(doc.ref, {
          membresia: "",
          servicioActivo: false,
          updatedAt: FieldValue.serverTimestamp(),
        });
      });
      console.log(
        `🛑 ${snap.size} membresía(s) de conductor expiradas por vencimiento.`
      );
    } catch (err) {
      console.error("❌ Error expirando membresías vencidas:", err.message);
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

exports.enviarPromocion = onCall(
  { region: "us-central1", timeoutSeconds: 15 },
  async (request) => {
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

    const ref = await db.collection("promociones").add({
      titulo,
      cuerpo,
      imagenUrl,
      audiencia,
      creadoPor: uid,
      creadoEn: FieldValue.serverTimestamp(),
      venceEn: Timestamp.fromMillis(Date.now() + diasVigencia * 86400000),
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
    const messageId = await getMessaging().send({
      ...mensaje,
      condition: TEMAS_PROMO[audiencia],
    });
    console.log(
      `📣 Promoción ${ref.id} (${audiencia}) enviada por ${uid}: "${titulo}" (${messageId})`
    );
    return { ok: true, id: ref.id };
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
    const mensajes = [];
    for (const doc of docs) {
      const data = doc.data();
      const texto = esConductor(data) ? textoRecordatorio(data, ahora) : null;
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

exports.estadisticasSolicitudEstado = onDocumentUpdated(
  { document: "solicitudes/{solicitudId}", region: "us-central1" },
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
