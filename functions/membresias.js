// Membresía del conductor: qué se avisa y a quién. Módulo puro (sin
// firebase-admin) para probarlo con `node --test`.

const { rolDe } = require("./usuarios");
const { ms, modoNuevo } = require("./condicion_conductor");

const DIA_MS = 24 * 60 * 60 * 1000;

/** Tope de conductores por recordatorio. */
const MAX_RECORDATORIOS = 200;

/** Igual que el panel: `rol`, o `tipoUsuario` en perfiles viejos. */
function esConductor(data) {
  return rolDe(data) === "conductor" ||
    rolDe({ tipoUsuario: data && data.tipoUsuario }) === "conductor";
}

/** ¿Esta escritura es la de un conductor que acaba de enviar un comprobante? */
function enviaComprobante(before, after) {
  const url = String((after && after.comprobanteUrl) || "");
  return url !== "" && url !== String((before && before.comprobanteUrl) || "");
}

/** Día del calendario en Colombia (UTC−5, sin horario de verano). */
function diaColombia(ms) {
  return Math.floor((ms - 5 * 60 * 60 * 1000) / DIA_MS);
}

/**
 * `{title, body}` según cuándo vence, o `null` si nunca ha tenido membresía.
 */
function textoRecordatorio(data, ahora) {
  const vence = data && data.membresiaVence;
  if (!vence || typeof vence.toMillis !== "function") return null;
  const activa = data.membresia === "activa" && vence.toMillis() > ahora;
  if (!activa) {
    return {
      title: "Tu membresía venció",
      body: "Renuévala para volver a recibir viajes en Ride.",
    };
  }
  const dias = diaColombia(vence.toMillis()) - diaColombia(ahora);
  const cuando = dias <= 0 ? "hoy" : dias === 1 ? "mañana" : `en ${dias} días`;
  return {
    title: `Tu membresía vence ${cuando}`,
    body: "Renuévala a tiempo para seguir recibiendo viajes.",
  };
}

// Desde la entrada en vigor (o para el grupo de prueba) no hay membresía:
// nada de lo que escriban versiones viejas activa, vence ni avisa (RF-57).
// `modo`: `{config, uid, ahora}`, con `config` = `config/comision`.

/** ¿Se avisa "¡Membresía activada!"? Solo fuera del modo nuevo. */
function avisaMembresiaActivada(before, after, { config, uid, ahora }) {
  const yaActiva = before ? before.membresia === "activa" : false;
  if (yaActiva || !after || after.membresia !== "activa" || !after.fcmToken) return false;
  return !modoNuevo(config, uid, ahora);
}

/**
 * Aviso a los administradores de `usuarios/{uid}`, o null (D3). El registro
 * de conductor avisa siempre "Nuevo conductor por validar"; el comprobante
 * de la membresía, solo antes de la entrada en vigor.
 */
function avisoActivacionConductor(before, after, { config, uid, ahora }) {
  if (!after) return null;
  const nombre = String(after.nombre || "Un conductor");
  if (enviaComprobante(before, after) && !modoNuevo(config, uid, ahora)) {
    return {
      title: "Comprobante recibido",
      body: `${nombre} envió el comprobante de su membresía, revisa.`,
    };
  }
  const eraSolicitud = before ? before.solicitudConductor === true : false;
  if (eraSolicitud || after.solicitudConductor !== true) return null;
  return {
    title: "Nuevo conductor por validar",
    body: `${nombre} se registró como conductor. Revisa su identidad.`,
  };
}

/** Recordatorio de vencimiento para [data] (`usuarios/{uid}`), o null. */
function recordatorioPara(data, uid, config, ahora) {
  if (!esConductor(data) || modoNuevo(config, uid, ahora)) return null;
  return textoRecordatorio(data, ahora);
}

/** ¿La tarea programada sigue venciendo membresías? Hasta la entrada en vigor. */
function siguenMembresias(config, ahora) {
  const vigor = ms(config && config.entradaEnVigor);
  return vigor == null || vigor > ahora;
}

module.exports = {
  MAX_RECORDATORIOS,
  esConductor,
  enviaComprobante,
  textoRecordatorio,
  avisaMembresiaActivada,
  avisoActivacionConductor,
  recordatorioPara,
  siguenMembresias,
};
