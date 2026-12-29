// Wompi: monto a pagar, firmas, enlace del pago y qué hacer con cada
// transacción (spec 001 RF-24 a RF-30, RF-47, RF-49, RF-54, RF-61).
//
// No lee secretos ni escribe en Firestore: quien llama pasa las llaves y
// escribe el resultado. Las consultas a la API reciben `fetch` para probarlas.
// Formatos según docs.wompi.co (widget-checkout-web, eventos,
// ambientes-y-llaves, transacciones).

const crypto = require("node:crypto");
const { ms, fallo, modoNuevo } = require("./condicion_conductor");

/** Saldo que recibe el conductor en cada recarga (RF-24). */
const RECARGAS = [2000, 5000, 10000, 15000, 20000];

const sha256 = (texto) => crypto.createHash("sha256").update(texto).digest("hex");

/**
 * Monto a pagar en pesos por un saldo [s] con porcentaje [p], cargo fijo [f]
 * e [iva] de Wompi: P = (S + (1 + IVA)·F) / (1 − (1 + IVA)·p), hacia arriba
 * a la centena (RF-61).
 */
function montoAPagar(s, p, f, iva) {
  const valores = [s, p, f, iva];
  if (!valores.every(Number.isFinite) || s <= 0 || p < 0 || f < 0 || iva < 0) {
    throw new Error("Tarifa o saldo inválidos");
  }
  const divisor = 1 - (1 + iva) * p;
  if (divisor <= 0) throw new Error("Porcentaje de Wompi inválido");
  // Redondeo a centavos antes del techo: evita que el ruido de coma flotante
  // suba una centena de más.
  const centavos = Math.round(((s + (1 + iva) * f) / divisor) * 100);
  return Math.ceil(centavos / 10000) * 100;
}

/**
 * Firma de integridad: SHA-256 de referencia + centavos + moneda
 * [+ expiración] + secreto, sin separadores.
 */
function firmaIntegridad(referencia, montoCentavos, moneda, secreto, expiracion = "") {
  return sha256(`${referencia}${montoCentavos}${moneda}${expiracion}${secreto}`);
}

/** Enlace del Web Checkout (GET https://checkout.wompi.co/p/). */
function urlCheckout({ llavePublica, secretoIntegridad, referencia, montoCentavos, moneda = "COP", redirectUrl, expiraEn }) {
  const expiracion = expiraEn ? expiraEn.toISOString() : "";
  const q = new URLSearchParams({
    "public-key": llavePublica,
    currency: moneda,
    "amount-in-cents": String(montoCentavos),
    reference: referencia,
    "signature:integrity": firmaIntegridad(referencia, montoCentavos, moneda, secretoIntegridad, expiracion),
  });
  if (redirectUrl) q.set("redirect-url", redirectUrl);
  if (expiracion) q.set("expiration-time", expiracion);
  return `https://checkout.wompi.co/p/?${q}`;
}

/**
 * ¿El evento lo firmó Wompi? SHA-256 de los valores de `signature.properties`
 * (rutas dentro de `data`) + `timestamp` + secreto de eventos.
 */
function verificarEvento(body, secreto) {
  const firma = body && body.signature;
  if (!secreto || !firma || !Array.isArray(firma.properties) || typeof firma.checksum !== "string") return false;
  if (body.timestamp == null || !body.data) return false;
  let cadena = "";
  for (const ruta of firma.properties) {
    const valor = String(ruta)
      .split(".")
      .reduce((o, k) => (o == null ? undefined : o[k]), body.data);
    if (valor == null) return false;
    cadena += valor;
  }
  const esperado = Buffer.from(sha256(`${cadena}${body.timestamp}${secreto}`), "hex");
  const recibido = Buffer.from(firma.checksum.toLowerCase(), "hex");
  return recibido.length === esperado.length && crypto.timingSafeEqual(recibido, esperado);
}

/** URL base de la API según el ambiente de la llave privada. */
function apiBase(llavePrivada) {
  if (typeof llavePrivada === "string" && llavePrivada.startsWith("prv_test_")) return "https://sandbox.wompi.co/v1";
  if (typeof llavePrivada === "string" && llavePrivada.startsWith("prv_prod_")) return "https://production.wompi.co/v1";
  throw new Error("Llave privada de Wompi inválida");
}

/**
 * Qué hacer con la transacción [tx] (consultada a Wompi, no la del evento) de
 * la recarga [recarga] (`recargas/{referencia}`):
 * - `{accion: "acreditar", marcas}`: sumar con `acreditarRecarga` y guardar
 *   `transaccionAcreditada` en la misma transacción (RF-26, RF-49).
 * - `{accion: "marcar", motivo, estado?}`: no tocar el saldo; visible al
 *   administrador (RF-26, RF-29, RF-30).
 * - `{accion: "ignorar", estado?}`: nada que acreditar; `estado` si cambia.
 * En la misma página de Wompi se puede intentar otra vez con la misma
 * referencia: mientras un intento siga en curso, la recarga está pendiente.
 */
function resolverTransaccion(recarga, tx, { cuentaEliminada = false } = {}) {
  const acreditada = recarga.transaccionAcreditada || null;

  if (tx.status === "APPROVED") {
    if (acreditada === tx.id) return { accion: "ignorar" };
    if (acreditada) return { accion: "marcar", motivo: "segunda_transaccion" };
    if (tx.amount_in_cents !== recarga.montoCentavos || tx.currency !== recarga.moneda) {
      return { accion: "marcar", motivo: "monto_distinto", estado: "revisar" };
    }
    // Cuenta eliminada: nadie podría usar ese saldo; lo revisa el
    // administrador (RF-54). Deshabilitada sí se acredita.
    if (cuentaEliminada) return { accion: "marcar", motivo: "cuenta_eliminada", estado: "revisar" };
    return { accion: "acreditar", marcas: recarga.estado === "vencida" ? ["aprobada_tarde"] : [] };
  }

  if (tx.status === "VOIDED" && acreditada === tx.id) return { accion: "marcar", motivo: "revertida" };

  if (tx.status === "PENDING" && !acreditada && (recarga.estado === "rechazada" || recarga.estado === "vencida")) {
    return { accion: "ignorar", estado: "pendiente" };
  }

  const otroEnCurso = Object.entries(recarga.transacciones || {})
    .some(([id, estado]) => id !== tx.id && estado === "PENDING");
  if ((tx.status === "DECLINED" || tx.status === "ERROR") && !acreditada && !otroEnCurso && recarga.estado === "pendiente") {
    return { accion: "ignorar", estado: "rechazada" };
  }
  return { accion: "ignorar" };
}

/** Un pago sigue "en proceso" hasta 72 h; después, vencido (RF-51). */
const PLAZO_PENDIENTE_MS = 72 * 60 * 60 * 1000;

/** Margen tras vencer el enlace (1 h) para dar por abandonado un pago. */
const MARGEN_ABANDONO_MS = 60 * 60 * 1000;

/** Porcentaje, cargo fijo e IVA de `config/comision` (RF-62). Sin ellos, error. */
function tarifa(config) {
  const t = [config && config.porcentajeWompi, config && config.cargoFijoWompi, config && config.iva];
  if (!t.every((v) => typeof v === "number" && Number.isFinite(v))) {
    throw fallo("failed-precondition", "Los abonos no están disponibles en este momento.");
  }
  return t;
}

/**
 * Desglose de las cinco recargas (RF-24, RF-61). Sin bonos en esta versión:
 * `bonosActivos` se ignora hasta que se construyan (RF-24).
 */
function cotizar(config) {
  const [p, f, iva] = tarifa(config);
  return RECARGAS.map((saldo) => {
    const montoPagar = montoAPagar(saldo, p, f, iva);
    return { saldo, bono: 0, costo: montoPagar - saldo, montoPagar };
  });
}

/**
 * ¿[uid] puede iniciar una recarga? (RF-54, RF-70). Antes del modo nuevo
 * (entrada en vigor o su fecha del grupo de prueba) nadie recarga:
 * `fase_previa`. Después, solo un conductor validado y activado (`activadoEn`) y
 * no deshabilitado: `no_habilitado`. Se mira también el perfil: la copia de
 * `deshabilitado` en `conductores_estado` tarda unos segundos.
 */
function puedeRecargar(estado, perfil, config, uid, ahora) {
  if (!modoNuevo(config, uid, ahora)) return { ok: false, motivo: "fase_previa" };
  const habilitado = !!perfil && perfil.deshabilitado !== true &&
    !!estado && estado.identidad === "validada" && estado.activadoEn != null && estado.deshabilitado !== true;
  return habilitado ? { ok: true } : { ok: false, motivo: "no_habilitado" };
}

/**
 * Datos de `recargas/{referencia}` (sin fechas). El monto lo fija el servidor
 * con la tarifa de ese momento y no cambia después (RF-47, CA-39).
 */
function nuevaRecarga({ conductorId, saldo, config }) {
  if (!RECARGAS.includes(saldo)) throw fallo("invalid-argument", "Ese abono ya no está disponible. Elige otro.");
  const [p, f, iva] = tarifa(config);
  const montoPagar = montoAPagar(saldo, p, f, iva);
  return {
    conductorId,
    saldo,
    bono: 0,
    montoPagar,
    montoCentavos: montoPagar * 100,
    moneda: "COP",
    porcentaje: p,
    cargoFijo: f,
    iva,
    estado: "pendiente",
    marcas: [],
    transacciones: {},
    transaccionAcreditada: null,
  };
}

/**
 * ¿Una recarga pendiente pasa a `vencida`? (RF-51). A las 72 h; o 1 h después
 * de vencer el enlace si nadie llegó a pagar: [sinPagos] es que Wompi confirmó
 * que no tiene transacciones de esa referencia.
 */
function vence(recarga, ahora, { sinPagos = false } = {}) {
  if (recarga.estado !== "pendiente") return false;
  const creada = ms(recarga.creadoEn);
  if (creada != null && creada + PLAZO_PENDIENTE_MS <= ahora) return true;
  const expira = ms(recarga.expiraEn);
  return sinPagos && Object.keys(recarga.transacciones || {}).length === 0 &&
    expira != null && expira + MARGEN_ABANDONO_MS <= ahora;
}

/**
 * Recargas que la conciliación consulta a Wompi: las pendientes y las
 * rechazadas o vencidas de las últimas 72 h: el conductor puede pagar en un
 * segundo intento con la misma referencia, o a última hora, y perderse ese
 * evento.
 */
function porConciliar(db, ahora) {
  const recargas = db.collection("recargas");
  return [
    recargas.where("estado", "==", "pendiente"),
    recargas.where("estado", "in", ["rechazada", "vencida"]).where("creadoEn", ">", new Date(ahora - PLAZO_PENDIENTE_MS)),
  ];
}

/**
 * Transacciones de [txs] con un estado distinto del guardado en
 * `recarga.transacciones`: con el mismo estado, `procesarTransaccion` no
 * cambiaría nada de una recarga pendiente (la conciliación las salta).
 */
const porProcesar = (recarga, txs) =>
  txs.filter((t) => ((recarga && recarga.transacciones) || {})[t.id] !== String(t.status || ""));

/** Id de transacción de Wompi (`1234-1610641025-49201`): va en la ruta de la API. */
const idTransaccionValido = (id) => typeof id === "string" && /^[A-Za-z0-9_-]{1,80}$/.test(id);

async function pedir(url, llavePrivada, fetchFn) {
  const r = await fetchFn(url, { headers: { Accept: "application/json", Authorization: `Bearer ${llavePrivada}` } });
  if (!r.ok) throw Object.assign(new Error(`Wompi respondió ${r.status}`), { status: r.status });
  return r.json();
}

/** `GET /transactions/{id}` con la llave privada: la fuente de verdad (RF-49). */
async function consultarTransaccion(llavePrivada, id, fetchFn = fetch) {
  if (!idTransaccionValido(id)) throw new Error("Id de transacción inválido");
  const json = await pedir(`${apiBase(llavePrivada)}/transactions/${id}`, llavePrivada, fetchFn);
  if (!json || !json.data || json.data.id !== id) throw new Error("Respuesta de Wompi inesperada");
  return json.data;
}

/**
 * Transacciones de la referencia [ref] para la conciliación (RF-51). Primero
 * prueba la búsqueda por referencia (`GET /transactions?reference=`, sin
 * confirmar en la documentación: punto 2 de la sección 5 del plan); si no
 * existe o falla, consulta los id que ya llegaron por evento o por el regreso.
 * `sinPagos`: Wompi respondió que no tiene ninguna. Con un error, o con otras
 * referencias (no filtró), no se sabe y es `false`.
 */
async function buscarTransacciones(llavePrivada, ref, idsConocidos = [], fetchFn = fetch) {
  const base = apiBase(llavePrivada);
  let lista = [];
  let sinPagos = false;
  try {
    const json = await pedir(`${base}/transactions?reference=${encodeURIComponent(ref)}`, llavePrivada, fetchFn);
    if (json && Array.isArray(json.data)) {
      lista = json.data.filter((t) => t && t.reference === ref && t.id);
      sinPagos = json.data.length === 0 && idsConocidos.length === 0;
    }
  } catch (_) {
    // Sin búsqueda por referencia: quedan los id conocidos.
  }
  for (const id of idsConocidos) {
    if (lista.some((t) => t.id === id)) continue;
    try {
      lista.push(await consultarTransaccion(llavePrivada, id, fetchFn));
    } catch (_) {
      // Se reintenta en la siguiente vuelta.
    }
  }
  return { lista, sinPagos };
}

module.exports = {
  RECARGAS,
  PLAZO_PENDIENTE_MS,
  montoAPagar,
  firmaIntegridad,
  urlCheckout,
  verificarEvento,
  apiBase,
  resolverTransaccion,
  cotizar,
  puedeRecargar,
  nuevaRecarga,
  vence,
  porConciliar,
  porProcesar,
  idTransaccionValido,
  consultarTransaccion,
  buscarTransacciones,
};
