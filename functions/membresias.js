// Membresía del conductor: qué se avisa y a quién. Módulo puro (sin
// firebase-admin) para probarlo con `node --test`.

const { rolDe } = require("./usuarios");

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

module.exports = { MAX_RECORDATORIOS, esConductor, enviaComprobante, textoRecordatorio };
