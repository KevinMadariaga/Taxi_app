// Membresía del conductor: qué se avisa y a quién. Módulo puro (sin
// firebase-admin) para probarlo con `node --test`.

const { rolDe } = require("./usuarios");
const { ms, modoNuevo, membresiaTerminada } = require("./condicion_conductor");
const { esEnvioDeRegistro } = require("./registro_conductor");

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

// Desde el fin de la membresía (`finMembresia` o la entrada en vigor, D-10b),
// y para el grupo de prueba desde su fecha, no hay membresía: nada de lo que
// escriban versiones viejas activa, vence ni avisa (RF-57).
// `modo`: `{config, uid, ahora}`, con `config` = `config/comision`.

/** ¿[uid] ya no tiene membresía? Por su fin o por el modo nuevo. */
const sinMembresia = (config, uid, ahora) => membresiaTerminada(config, ahora) || modoNuevo(config, uid, ahora);

/** ¿Se avisa "¡Membresía activada!"? Solo antes del fin de la membresía. */
function avisaMembresiaActivada(before, after, { config, uid, ahora }) {
  const yaActiva = before ? before.membresia === "activa" : false;
  if (yaActiva || !after || after.membresia !== "activa" || !after.fcmToken) return false;
  return !sinMembresia(config, uid, ahora);
}

/**
 * Aviso a los administradores de `usuarios/{uid}`, o null (D3). Cada envío
 * del registro de conductor avisa "Nuevo conductor por validar", también un
 * reenvío con la marca ya en true (004 RF-33); el comprobante de la
 * membresía, solo antes del fin de la membresía.
 */
function avisoActivacionConductor(before, after, { config, uid, ahora }) {
  if (!after) return null;
  const nombre = String(after.nombre || "Un conductor");
  if (enviaComprobante(before, after) && !sinMembresia(config, uid, ahora)) {
    return {
      title: "Comprobante recibido",
      body: `${nombre} envió el comprobante de su membresía, revisa.`,
    };
  }
  if (!esEnvioDeRegistro(before, after)) return null;
  return {
    title: "Nuevo conductor por validar",
    body: `${nombre} se registró como conductor. Revisa su identidad.`,
  };
}

/** Recordatorio de vencimiento para [data] (`usuarios/{uid}`), o null. */
function recordatorioPara(data, uid, config, ahora) {
  if (!esConductor(data) || sinMembresia(config, uid, ahora)) return null;
  return textoRecordatorio(data, ahora);
}

/** ¿La tarea programada sigue venciendo membresías? Hasta su fin. */
function siguenMembresias(config, ahora) {
  return !membresiaTerminada(config, ahora);
}

/**
 * "Terminar membresías" (D-19, RF-72): con la entrada en vigor ya terminó con
 * ella; con `finMembresia` ya está hecho; si no, se escribe una sola vez.
 */
function decidirFinMembresia(config) {
  if (ms(config && config.entradaEnVigor) != null) return { yaTerminada: true, porComision: true };
  const fin = ms(config && config.finMembresia);
  if (fin != null) return { yaTerminada: true, finMembresia: fin };
  return { escribir: true };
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
  decidirFinMembresia,
};
