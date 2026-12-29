/**
 * Llegada del conductor en vivo, en la pantalla de bloqueo del cliente
 * (Android): una notificación fija y silenciosa con barra de progreso que se
 * actualiza mientras el conductor va a recogerlo y luego hasta el destino.
 *
 * Con la pantalla del viaje abierta la app la actualiza sola
 * (`ClientTripViewModel._alertProgress`). Esto cubre cuando el teléfono la
 * duerme o la cierra: cada actualización es un push solo de datos que dibuja
 * `firebaseMessagingBackgroundHandler` en el mismo id de notificación.
 *
 * Para no gastar: una cada [INTERVALO_MS] o cada [PASO_METROS] recorridos, lo
 * que pase primero (unas 10-20 por viaje). En ruta, una por minuto.
 *
 * Módulo puro (sin `firebase-admin`), para testear con `node --test`.
 */

const INTERVALO_MS = 30 * 1000;
const PASO_METROS = 100;
/** En ruta el conductor envía cada 60 s: menos, para no saltarse uno por segundos. */
const INTERVALO_VIAJE_MS = 45 * 1000;

/** Velocidad promedio para estimar minutos; también la usa el aviso "Tu conductor está cerca" (index.js). */
const VELOCIDAD_M_POR_MIN = (25 * 1000) / 60;

/**
 * En qué parte va el viaje.
 * @param {string} estado Ya normalizado (minúsculas, con espacio).
 * @returns {"llegando"|"llego"|"viajando"|"fin"}
 */
function etapa(estado) {
  if (estado === "asignado") return "llegando";
  if (estado === "en espera" || estado === "en camino") return "llego";
  if (estado === "en ruta") return "viajando";
  return "fin";
}

/**
 * ¿Toca enviar otra actualización mientras llega?
 * @param {{at:number, lat:number, lng:number}|null} previo Último envío.
 * @param {number} ahora ms.
 * @param {number|null} movidoMetros Desde el último envío.
 * @param {string} [e] Etapa.
 */
function debeActualizar(previo, ahora, movidoMetros, e) {
  if (!previo) return true;
  if (e === "viajando") return ahora - previo.at >= INTERVALO_VIAJE_MS;
  if (ahora - previo.at >= INTERVALO_MS) return true;
  return movidoMetros != null && movidoMetros >= PASO_METROS;
}

/** Igual que `MapHelper.formatDistanceMeters` de la app. */
function formatoDistancia(metros) {
  if (metros < 1000) return `${Math.round(metros)} m`;
  return `${(metros / 1000).toFixed(2)} km`;
}

function minutosPara(metros) {
  return Math.max(1, Math.round(metros / VELOCIDAD_M_POR_MIN));
}

/**
 * Lo que muestra la notificación. `null` en "fin": se quita.
 *
 * @param {object} p
 * @param {"llegando"|"llego"|"viajando"|"fin"} p.etapa
 * @param {number} [p.distancia] Metros que faltan para la recogida o el destino.
 * @param {number} [p.distanciaInicial] Metros al empezar el tramo.
 * @param {string} [p.destino] Dirección del destino.
 * @param {{nombre?:string, placa?:string, modelo?:string, color?:string}} [p.conductor]
 * @param {string} [p.codigo] Código de recogida, si no se ha validado.
 * @returns {{title:string, body:string, progreso:number}|null}
 */
function contenido({ etapa: e, distancia, distanciaInicial, conductor = {}, codigo, destino }) {
  const placa = (conductor.placa || "").trim();
  if (e === "llego") {
    const partes = ["Te espera", placa, codigo ? `Código ${codigo}` : ""];
    return {
      title: "Tu conductor llegó",
      body: partes.filter(Boolean).join(" · "),
      progreso: 100,
    };
  }
  if ((e !== "llegando" && e !== "viajando") || distancia == null) return null;

  const inicial = Math.max(distanciaInicial || 0, distancia);
  const progreso = inicial > 0 ? Math.round(((inicial - distancia) / inicial) * 100) : 0;
  if (e === "viajando") {
    return {
      title: `Llegas en ${minutosPara(distancia)} min · ${formatoDistancia(distancia)}`,
      body: [(destino || "").trim(), placa].filter(Boolean).join(" · "),
      // Llena solo al terminar: el widget de iPhone la lee como "Llegó".
      progreso: Math.min(99, Math.max(0, progreso)),
    };
  }
  const vehiculo = [conductor.modelo, conductor.color]
    .map((p) => (p || "").trim())
    .filter(Boolean)
    .join(" ");
  const nombre = (conductor.nombre || "").trim() || "Tu conductor";
  return {
    title: `Llega en ${minutosPara(distancia)} min · ${formatoDistancia(distancia)}`,
    body: [nombre, vehiculo, placa].filter(Boolean).join(" · "),
    progreso: Math.min(100, Math.max(0, progreso)),
  };
}

/**
 * Push solo de datos para Android: la notificación la dibuja la app, en el id
 * fijo de progreso. Sin bloque `apns`: en iPhone esto será una Live Activity.
 *
 * @param {string} token FCM del cliente.
 * @param {string} solicitudId
 * @param {{title:string, body:string, progreso:number}|null} c `null`: quitarla.
 */
function mensaje(token, solicitudId, c) {
  const data = { type: "llegada_en_vivo", solicitudId, fin: c ? "0" : "1" };
  if (c) {
    data.title = c.title;
    data.body = c.body;
    data.progreso = String(c.progreso);
  }
  return {
    token,
    data,
    android: {
      priority: "high",
      // Si el teléfono estaba sin señal, solo importa la última.
      collapseKey: `llegada_en_vivo_${solicitudId}`.slice(0, 64),
      ttl: INTERVALO_MS * 2,
    },
  };
}

/** El de `LiveArrivalService.appGroupId` (app) y el widget de Xcode. */
const APP_GROUP_ID = "group.com.taxiya.app.liveactivity";

/**
 * Lo mismo para iPhone: actualiza (o termina) la Live Activity con su token.
 * `content-state` lleva las claves del `ContentState` del widget
 * (`ios/RideLiveActivity`): title, body, progress (0 a 1).
 *
 * Prioridad 5 para el avance (Apple la reparte sin gastar el cupo) y 10 para
 * "llegó" y el cierre, que no pueden esperar.
 *
 * @param {string} token FCM del cliente.
 * @param {string} liveToken Token de la Live Activity.
 * @param {{title:string, body:string, progreso:number}|null} c `null`: terminarla.
 * @param {number} ahoraMs
 */
function mensajeIos(token, liveToken, c, ahoraMs) {
  const segundos = Math.floor(ahoraMs / 1000);
  const aps = {
    timestamp: segundos,
    event: c ? "update" : "end",
    "content-state": c
      ? { appGroupId: APP_GROUP_ID, title: c.title, body: c.body, progress: c.progreso / 100 }
      : { appGroupId: APP_GROUP_ID },
  };
  if (!c) aps["dismissal-date"] = segundos;
  const urgente = !c || c.progreso >= 100;
  return {
    token,
    apns: {
      live_activity_token: liveToken,
      headers: { "apns-priority": urgente ? "10" : "5" },
      payload: { aps },
    },
  };
}

module.exports = {
  APP_GROUP_ID,
  mensajeIos,
  INTERVALO_MS,
  VELOCIDAD_M_POR_MIN,
  etapa,
  debeActualizar,
  formatoDistancia,
  contenido,
  mensaje,
};
