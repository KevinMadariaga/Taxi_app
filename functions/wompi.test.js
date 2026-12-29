// Correr: cd functions && node --test
// Valores ficticios o los ejemplos públicos de docs.wompi.co; ninguna llave real.

const test = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("node:crypto");

const {
  RECARGAS,
  montoAPagar,
  firmaIntegridad,
  urlCheckout,
  verificarEvento,
  apiBase,
  resolverTransaccion,
} = require("./wompi");

const TARIFA = [0.0265, 700, 0.19];

test("monto a pagar: saldo + costo de Wompi, hacia arriba a la centena (CA-16)", () => {
  assert.deepEqual(RECARGAS, [2000, 5000, 10000, 15000, 20000]);
  assert.equal(montoAPagar(2000, ...TARIFA), 3000);
  assert.equal(montoAPagar(5000, ...TARIFA), 6100);
  assert.equal(montoAPagar(10000, ...TARIFA), 11200);
  assert.equal(montoAPagar(15000, ...TARIFA), 16400);
  assert.equal(montoAPagar(20000, ...TARIFA), 21600);
});

test("lo que queda tras Wompi cubre el saldo", () => {
  for (const s of RECARGAS) {
    const p = montoAPagar(s, ...TARIFA);
    const costo = (p * TARIFA[0] + TARIFA[1]) * (1 + TARIFA[2]);
    assert.ok(p - costo >= s, `${s}`);
  }
});

test("cambiar la tarifa en el servidor cambia el monto (CA-39)", () => {
  assert.equal(montoAPagar(10000, 0.0265, 800, 0.19), 11400);
  assert.equal(montoAPagar(10000, 0, 0, 0.19), 10000);
});

test("monto a pagar rechaza valores inválidos", () => {
  assert.throws(() => montoAPagar(0, ...TARIFA));
  assert.throws(() => montoAPagar(10000, 1, 700, 0.19));
  assert.throws(() => montoAPagar(10000, Number.NaN, 700, 0.19));
});

test("firma de integridad: ejemplo de la documentación", () => {
  const secreto = "prod_integrity_Z5mMke9x0k8gpErbDqwrJXMqsI6SFli6";
  assert.equal(
    firmaIntegridad("sk8-438k4-xmxm392-sn2m", 2490000, "COP", secreto),
    "37c8407747e595535433ef8f6a811d853cd943046624a0ec04662b17bbf33bf5",
  );
});

test("firma de integridad con expiración: la fecha va antes del secreto", () => {
  const cadena = "sk8-438k4-xmxm392-sn2m2490000COP2023-06-09T20:28:50.000Zsecreto";
  const esperado = crypto.createHash("sha256").update(cadena).digest("hex");
  assert.equal(
    firmaIntegridad("sk8-438k4-xmxm392-sn2m", 2490000, "COP", "secreto", "2023-06-09T20:28:50.000Z"),
    esperado,
  );
});

test("enlace del Web Checkout con firma, regreso y vencimiento", () => {
  const expira = new Date(Date.UTC(2026, 11, 21, 16));
  const url = new URL(
    urlCheckout({
      llavePublica: "pub_test_ficticia",
      secretoIntegridad: "test_integrity_ficticio",
      referencia: "ref1",
      montoCentavos: 1120000,
      redirectUrl: "https://ejemplo.test/regreso",
      expiraEn: expira,
    }),
  );
  assert.equal(url.origin + url.pathname, "https://checkout.wompi.co/p/");
  const q = url.searchParams;
  assert.equal(q.get("public-key"), "pub_test_ficticia");
  assert.equal(q.get("currency"), "COP");
  assert.equal(q.get("amount-in-cents"), "1120000");
  assert.equal(q.get("reference"), "ref1");
  assert.equal(q.get("redirect-url"), "https://ejemplo.test/regreso");
  assert.equal(q.get("expiration-time"), "2026-12-21T16:00:00.000Z");
  assert.equal(
    q.get("signature:integrity"),
    firmaIntegridad("ref1", 1120000, "COP", "test_integrity_ficticio", "2026-12-21T16:00:00.000Z"),
  );
});

// Evento del ejemplo de docs.wompi.co/docs/colombia/eventos/. El checksum que
// muestra la documentación no corresponde a su propia cadena, así que se
// compara contra el SHA-256 de la cadena documentada.
const SECRETO_EVENTOS = "prod_events_OcHnIzeBl5socpwByQ4hA52Em3USQ93Z";
const CHECKSUM = crypto
  .createHash("sha256")
  .update("1234-1610641025-49201APPROVED44900001530291411" + SECRETO_EVENTOS)
  .digest("hex");
const evento = (checksum = CHECKSUM, status = "APPROVED") => ({
  event: "transaction.updated",
  data: {
    transaction: {
      id: "1234-1610641025-49201",
      amount_in_cents: 4490000,
      reference: "MZQ3X2DE2SMX",
      currency: "COP",
      status,
    },
  },
  environment: "prod",
  signature: {
    properties: ["transaction.id", "transaction.status", "transaction.amount_in_cents"],
    checksum,
  },
  timestamp: 1530291411,
});

test("evento con firma válida (también en mayúsculas)", () => {
  assert.equal(verificarEvento(evento(), SECRETO_EVENTOS), true);
  assert.equal(verificarEvento(evento(CHECKSUM.toUpperCase()), SECRETO_EVENTOS), true);
});

test("evento con firma inválida, alterado o incompleto", () => {
  assert.equal(verificarEvento(evento("0".repeat(64)), SECRETO_EVENTOS), false);
  assert.equal(verificarEvento(evento(CHECKSUM, "DECLINED"), SECRETO_EVENTOS), false);
  assert.equal(verificarEvento(evento(), "otro_secreto"), false);
  assert.equal(verificarEvento({}, SECRETO_EVENTOS), false);
  assert.equal(verificarEvento(null, SECRETO_EVENTOS), false);
  assert.equal(verificarEvento(evento(), ""), false);
  const sinPropiedad = evento();
  sinPropiedad.signature.properties = ["transaction.no_existe"];
  assert.equal(verificarEvento(sinPropiedad, SECRETO_EVENTOS), false);
});

test("base de la API según la llave privada", () => {
  assert.equal(apiBase("prv_test_ficticia"), "https://sandbox.wompi.co/v1");
  assert.equal(apiBase("prv_prod_ficticia"), "https://production.wompi.co/v1");
  assert.throws(() => apiBase("pub_test_ficticia"));
  assert.throws(() => apiBase(undefined));
});

const recarga = (extra = {}) => ({
  montoCentavos: 2160000,
  moneda: "COP",
  estado: "pendiente",
  transaccionAcreditada: null,
  ...extra,
});
const tx = (extra = {}) => ({
  id: "tx1",
  status: "APPROVED",
  amount_in_cents: 2160000,
  currency: "COP",
  reference: "ref1",
  ...extra,
});

test("aprobada que coincide → acreditar", () => {
  assert.deepEqual(resolverTransaccion(recarga(), tx()), { accion: "acreditar", marcas: [] });
});

test("mismo evento repetido → ignorar (CA-17)", () => {
  const acreditada = recarga({ estado: "aprobada", transaccionAcreditada: "tx1" });
  assert.deepEqual(resolverTransaccion(acreditada, tx()), { accion: "ignorar" });
});

test("segunda transacción aprobada con la misma referencia → marcar (CA-17)", () => {
  const acreditada = recarga({ estado: "aprobada", transaccionAcreditada: "tx1" });
  assert.deepEqual(resolverTransaccion(acreditada, tx({ id: "tx2" })), {
    accion: "marcar",
    motivo: "segunda_transaccion",
  });
});

test("monto o moneda distintos → marcar sin acreditar (CA-19)", () => {
  const esperado = { accion: "marcar", motivo: "monto_distinto", estado: "revisar" };
  assert.deepEqual(resolverTransaccion(recarga(), tx({ amount_in_cents: 1000000 })), esperado);
  assert.deepEqual(resolverTransaccion(recarga(), tx({ currency: "USD" })), esperado);
});

test("aprobada tras vencida → acreditar con aprobada_tarde (RF-28)", () => {
  assert.deepEqual(resolverTransaccion(recarga({ estado: "vencida" }), tx()), {
    accion: "acreditar",
    marcas: ["aprobada_tarde"],
  });
});

test("aprobada tras una rechazada de la misma referencia → acreditar", () => {
  assert.deepEqual(resolverTransaccion(recarga({ estado: "rechazada" }), tx({ id: "tx2" })), {
    accion: "acreditar",
    marcas: [],
  });
});

test("reversión de la acreditada → marcar revertida (CA-19)", () => {
  const acreditada = recarga({ estado: "aprobada", transaccionAcreditada: "tx1" });
  assert.deepEqual(resolverTransaccion(acreditada, tx({ status: "VOIDED" })), {
    accion: "marcar",
    motivo: "revertida",
  });
});

test("rechazada o con error sin acreditar → rechazada; pendiente → ignorar", () => {
  for (const status of ["DECLINED", "ERROR"]) {
    assert.deepEqual(resolverTransaccion(recarga(), tx({ status })), {
      accion: "ignorar",
      estado: "rechazada",
    });
  }
  assert.deepEqual(resolverTransaccion(recarga(), tx({ status: "PENDING" })), { accion: "ignorar" });
});

test("un segundo intento en curso devuelve la recarga a pendiente, y el rechazo del primero no la cierra", () => {
  for (const estado of ["rechazada", "vencida"]) {
    const r = recarga({ estado, transacciones: { tx1: "DECLINED" } });
    assert.deepEqual(resolverTransaccion(r, tx({ id: "tx2", status: "PENDING" })), { accion: "ignorar", estado: "pendiente" });
  }
  const conOtro = recarga({ transacciones: { tx1: "DECLINED", tx2: "PENDING" } });
  assert.deepEqual(resolverTransaccion(conOtro, tx({ status: "DECLINED" })), { accion: "ignorar" });
  // El que estaba en curso sí la cierra.
  assert.deepEqual(resolverTransaccion(conOtro, tx({ id: "tx2", status: "DECLINED" })), { accion: "ignorar", estado: "rechazada" });
  const acreditada = recarga({ estado: "aprobada", transaccionAcreditada: "tx1" });
  assert.deepEqual(resolverTransaccion(acreditada, tx({ id: "tx2", status: "PENDING" })), { accion: "ignorar" });
});

test("rechazo de otra transacción no toca una recarga ya acreditada ni una vencida", () => {
  const acreditada = recarga({ estado: "aprobada", transaccionAcreditada: "tx1" });
  assert.deepEqual(resolverTransaccion(acreditada, tx({ id: "tx2", status: "DECLINED" })), {
    accion: "ignorar",
  });
  assert.deepEqual(resolverTransaccion(acreditada, tx({ id: "tx2", status: "VOIDED" })), {
    accion: "ignorar",
  });
  assert.deepEqual(resolverTransaccion(recarga({ estado: "vencida" }), tx({ status: "DECLINED" })), {
    accion: "ignorar",
  });
});

// ── 001-T6: cotizar, crear, consultar y conciliar ───────────────────────

const {
  PLAZO_PENDIENTE_MS,
  cotizar,
  puedeRecargar,
  nuevaRecarga,
  vence,
  porProcesar,
  idTransaccionValido,
  consultarTransaccion,
  buscarTransacciones,
} = require("./wompi");

const CONFIG = { porcentajeWompi: 0.0265, cargoFijoWompi: 700, iva: 0.19, bonosActivos: false };

test("cotizar: las cinco recargas con su desglose y sin bono (CA-16)", () => {
  assert.deepEqual(cotizar(CONFIG), [
    { saldo: 2000, bono: 0, costo: 1000, montoPagar: 3000 },
    { saldo: 5000, bono: 0, costo: 1100, montoPagar: 6100 },
    { saldo: 10000, bono: 0, costo: 1200, montoPagar: 11200 },
    { saldo: 15000, bono: 0, costo: 1400, montoPagar: 16400 },
    { saldo: 20000, bono: 0, costo: 1600, montoPagar: 21600 },
  ]);
});

test("cotizar sin la tarifa en el servidor falla en vez de inventarla", () => {
  assert.throws(() => cotizar(undefined));
  assert.throws(() => cotizar({ porcentajeWompi: 0.0265 }));
});

test("solo un conductor activado y no deshabilitado puede recargar (CA-33)", () => {
  const validado = { identidad: "validada", activadoEn: 1, saldo: 0 };
  const perfil = { rol: "conductor" };
  const AHORA = Date.UTC(2026, 11, 22, 15);
  const vigente = { entradaEnVigor: { toMillis: () => AHORA - 1000 } };
  const r = (estado, p = perfil) => puedeRecargar(estado, p, vigente, "c1", AHORA);
  assert.deepEqual(r(validado), { ok: true });
  assert.deepEqual(r({ identidad: "en_revision" }), { ok: false, motivo: "no_habilitado" });
  // Validado sin activar (004 CA-27).
  assert.deepEqual(r({ ...validado, activadoEn: null }), { ok: false, motivo: "no_habilitado" });
  assert.deepEqual(r({ identidad: "validada", saldo: 0 }), { ok: false, motivo: "no_habilitado" });
  assert.deepEqual(r(undefined), { ok: false, motivo: "no_habilitado" });
  assert.deepEqual(r({ ...validado, deshabilitado: true }), { ok: false, motivo: "no_habilitado" });
  // La copia en `conductores_estado` tarda: se mira también el perfil.
  assert.deepEqual(r(validado, { rol: "conductor", deshabilitado: true }), { ok: false, motivo: "no_habilitado" });
  assert.deepEqual(puedeRecargar(validado, undefined, vigente, "c1", AHORA), { ok: false, motivo: "no_habilitado" });
});

test("fase previa: nadie recarga salvo el grupo de prueba desde su fecha (RF-54, RF-70, CA-46)", () => {
  const validado = { identidad: "validada", activadoEn: 1, saldo: 0 };
  const perfil = { rol: "conductor" };
  const AHORA = Date.UTC(2026, 11, 22, 15);
  const ts = (ms) => ({ toMillis: () => ms });
  for (const config of [null, {}, { finMembresia: ts(AHORA - 1000) }, { entradaEnVigor: ts(AHORA + 1000) }]) {
    assert.deepEqual(puedeRecargar(validado, perfil, config, "c1", AHORA), { ok: false, motivo: "fase_previa" }, JSON.stringify(config));
  }
  // Fuera del modo nuevo el motivo es la fase, también sin validar.
  assert.deepEqual(puedeRecargar({ identidad: "en_revision" }, perfil, {}, "c1", AHORA), { ok: false, motivo: "fase_previa" });
  const grupo = { pruebas: { c1: ts(AHORA - 1000), c2: ts(AHORA + 1000) } };
  assert.deepEqual(puedeRecargar(validado, perfil, grupo, "c1", AHORA), { ok: true });
  assert.deepEqual(puedeRecargar(validado, perfil, grupo, "c2", AHORA), { ok: false, motivo: "fase_previa" });
  assert.deepEqual(puedeRecargar(validado, perfil, grupo, "c3", AHORA), { ok: false, motivo: "fase_previa" });
});

test("nueva recarga: el servidor fija monto y tarifa; otro saldo se rechaza (CA-39)", () => {
  const r = nuevaRecarga({ conductorId: "c1", saldo: 20000, config: CONFIG });
  assert.deepEqual(r, {
    conductorId: "c1",
    saldo: 20000,
    bono: 0,
    montoPagar: 21600,
    montoCentavos: 2160000,
    moneda: "COP",
    porcentaje: 0.0265,
    cargoFijo: 700,
    iva: 0.19,
    estado: "pendiente",
    marcas: [],
    transacciones: {},
    transaccionAcreditada: null,
  });
  for (const saldo of [25000, 1, "20000", -10000, undefined]) {
    assert.throws(() => nuevaRecarga({ conductorId: "c1", saldo, config: CONFIG }), { code: "invalid-argument" });
  }
});

test("la recarga de $50.000 ya no existe: se rechaza con un mensaje claro (CA-16)", () => {
  let r;
  assert.throws(
    () => {
      r = nuevaRecarga({ conductorId: "c1", saldo: 50000, config: CONFIG });
    },
    { code: "invalid-argument", message: "Ese abono ya no está disponible. Elige otro." },
  );
  assert.equal(r, undefined);
});

test("una recarga ya creada conserva su monto aunque cambie la tarifa (CA-39)", () => {
  const creada = nuevaRecarga({ conductorId: "c1", saldo: 10000, config: CONFIG });
  const otra = nuevaRecarga({ conductorId: "c1", saldo: 10000, config: { ...CONFIG, cargoFijoWompi: 800 } });
  assert.equal(creada.montoPagar, 11200);
  assert.equal(otra.montoPagar, 11400);
});

test("pendiente a las 72 h → vencida; antes, o ya resuelta, no (CA-20)", () => {
  const creadoEn = { toMillis: () => 1_000_000 };
  const pendiente = { estado: "pendiente", creadoEn };
  assert.equal(PLAZO_PENDIENTE_MS, 72 * 60 * 60 * 1000);
  assert.equal(vence(pendiente, 1_000_000 + PLAZO_PENDIENTE_MS - 1), false);
  assert.equal(vence(pendiente, 1_000_000 + PLAZO_PENDIENTE_MS), true);
  assert.equal(vence({ estado: "aprobada", creadoEn }, 1_000_000 + PLAZO_PENDIENTE_MS), false);
  assert.equal(vence({ estado: "pendiente" }, Date.now()), false);
});

test("sin ningún pago vence 1 h después del enlace, solo si Wompi lo confirma", () => {
  const HORA = 60 * 60 * 1000;
  const en = (t) => ({ toMillis: () => t });
  const r = { estado: "pendiente", creadoEn: en(0), expiraEn: en(HORA), transacciones: {} };
  assert.equal(vence(r, 2 * HORA, { sinPagos: true }), true);
  assert.equal(vence(r, 2 * HORA - 1, { sinPagos: true }), false);
  assert.equal(vence(r, 2 * HORA), false);
  assert.equal(vence({ ...r, transacciones: { tx1: "PENDING" } }, 2 * HORA, { sinPagos: true }), false);
  assert.equal(vence({ ...r, expiraEn: undefined }, 2 * HORA, { sinPagos: true }), false);
});

test("sinPagos: solo con una respuesta vacía de Wompi", async () => {
  const url = `${BASE}/transactions?reference=ref1`;
  const con = async (respuestas, ids = []) =>
    (await buscarTransacciones("prv_test_ficticia", "ref1", ids, fetchFalso(respuestas))).sinPagos;
  assert.equal(await con({ [url]: { data: [] } }), true);
  assert.equal(await con({ [url]: { data: [] } }, ["tx1"]), false);
  assert.equal(await con({ [url]: { data: [tx({ reference: "otra" })] } }), false);
  assert.equal(await con({}), false);
});

test("conciliar salta las transacciones con el mismo estado guardado", () => {
  const txs = [tx({ id: "tx1", status: "PENDING" }), tx({ id: "tx2", status: "APPROVED" }), tx({ id: "tx3", status: "DECLINED" })];
  const rec = recarga({ transacciones: { tx1: "PENDING", tx2: "PENDING" } });
  assert.deepEqual(porProcesar(rec, txs).map((t) => t.id), ["tx2", "tx3"]);
  assert.equal(porProcesar(recarga(), txs).length, 3);
});

test("cuenta eliminada: un pago aprobado no se acredita y queda para revisión (CA-33)", () => {
  assert.deepEqual(resolverTransaccion(recarga(), tx(), { cuentaEliminada: true }), {
    accion: "marcar",
    motivo: "cuenta_eliminada",
    estado: "revisar",
  });
  // Lo que no se iba a acreditar sigue igual.
  const acreditada = recarga({ estado: "aprobada", transaccionAcreditada: "tx1" });
  assert.deepEqual(resolverTransaccion(acreditada, tx(), { cuentaEliminada: true }), { accion: "ignorar" });
});

test("id de transacción: solo el formato de Wompi", () => {
  assert.equal(idTransaccionValido("1234-1610641025-49201"), true);
  assert.equal(idTransaccionValido("12-1-1_test"), true);
  for (const id of ["", "../x", "a/b", "a?b", "x".repeat(81), null, 12]) {
    assert.equal(idTransaccionValido(id), false, String(id));
  }
});

/** `fetch` falso: responde según la ruta pedida y guarda las llamadas. */
function fetchFalso(rutas) {
  const llamadas = [];
  const fn = async (url, opciones) => {
    llamadas.push({ url, auth: opciones && opciones.headers && opciones.headers.Authorization });
    const r = rutas[url];
    if (!r) return { ok: false, status: 404, json: async () => ({}) };
    return { ok: true, status: 200, json: async () => r };
  };
  fn.llamadas = llamadas;
  return fn;
}

const BASE = "https://sandbox.wompi.co/v1";

test("consultar una transacción usa la llave privada; 404 lleva el estado", async () => {
  const f = fetchFalso({ [`${BASE}/transactions/tx1`]: { data: tx() } });
  assert.deepEqual(await consultarTransaccion("prv_test_ficticia", "tx1", f), tx());
  assert.equal(f.llamadas[0].auth, "Bearer prv_test_ficticia");
  await assert.rejects(consultarTransaccion("prv_test_ficticia", "tx9", f), { status: 404 });
  await assert.rejects(consultarTransaccion("prv_test_ficticia", "../x", f));
});

test("conciliar: con búsqueda por referencia usa esa lista (punto 2 de Wompi)", async () => {
  const f = fetchFalso({
    [`${BASE}/transactions?reference=ref1`]: { data: [tx(), tx({ id: "tx2", reference: "otra" })] },
  });
  assert.deepEqual(await buscarTransacciones("prv_test_ficticia", "ref1", [], f), { lista: [tx()], sinPagos: false });
});

test("conciliar: sin búsqueda por referencia consulta los id conocidos", async () => {
  const f = fetchFalso({
    [`${BASE}/transactions/tx1`]: { data: tx() },
    [`${BASE}/transactions/tx2`]: { data: tx({ id: "tx2", status: "DECLINED" }) },
  });
  const { lista: r } = await buscarTransacciones("prv_test_ficticia", "ref1", ["tx1", "tx2", "tx9"], f);
  assert.deepEqual(r.map((t) => t.id), ["tx1", "tx2"]);
  await assert.rejects(buscarTransacciones("pub_test_ficticia", "ref1", ["tx1"], f), /Llave privada/);
});

test("ninguna llave ni secreto de Wompi en el código (CA-35)", () => {
  const fs = require("node:fs");
  const path = require("node:path");
  // Ejemplos públicos de docs.wompi.co que usan las pruebas de firma.
  const permitidos = new Set([
    "prod_integrity_Z5mMke9x0k8gpErbDqwrJXMqsI6SFli6",
    "prod_events_OcHnIzeBl5socpwByQ4hA52Em3USQ93Z",
  ]);
  const patron = /\b(?:(?:prv|pub)_(?:test|prod|stagtest)_|(?:test|prod|stagtest)_(?:integrity|events)_)[A-Za-z0-9]{16,}/g;
  const raiz = path.join(__dirname, "..");
  const archivos = [
    ...fs.readdirSync(__dirname).filter((f) => f.endsWith(".js")).map((f) => path.join(__dirname, f)),
    ...fs.readdirSync(path.join(raiz, "lib"), { recursive: true })
      .filter((f) => f.endsWith(".dart"))
      .map((f) => path.join(raiz, "lib", f)),
  ];
  const hallados = [];
  for (const archivo of archivos) {
    for (const m of fs.readFileSync(archivo, "utf8").match(patron) || []) {
      if (!permitidos.has(m)) hallados.push(`${path.relative(raiz, archivo)}: ${m.slice(0, 12)}…`);
    }
  }
  assert.deepEqual(hallados, []);
});
