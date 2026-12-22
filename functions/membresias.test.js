// Correr: cd functions && node --test

const test = require("node:test");
const assert = require("node:assert/strict");

const { esConductor, enviaComprobante, textoRecordatorio } = require("./membresias");

// 10:00 en Colombia.
const AHORA = Date.UTC(2026, 11, 16, 15);
const HORA = 60 * 60 * 1000;
const con = (ms, membresia = "activa") => ({
  membresia,
  membresiaVence: { toMillis: () => ms },
});

test("cuenta por día del calendario, no por bloques de 24 h", () => {
  const titulo = (horas) => textoRecordatorio(con(AHORA + horas * HORA), AHORA).title;
  assert.equal(titulo(2), "Tu membresía vence hoy");
  assert.equal(titulo(15), "Tu membresía vence mañana");
  assert.equal(titulo(24 * 3), "Tu membresía vence en 3 días");
});

test("vencida o revocada: venció; sin membresía nunca: nada", () => {
  assert.equal(textoRecordatorio(con(AHORA - HORA), AHORA).title, "Tu membresía venció");
  assert.equal(textoRecordatorio(con(AHORA - HORA, ""), AHORA).title, "Tu membresía venció");
  assert.equal(textoRecordatorio({ rol: "conductor" }, AHORA), null);
  assert.equal(textoRecordatorio(undefined, AHORA), null);
});

test("conductor por rol o por el campo viejo", () => {
  assert.equal(esConductor({ rol: "Conductor" }), true);
  assert.equal(esConductor({ tipoUsuario: "conductor" }), true);
  assert.equal(esConductor({ rol: "cliente" }), false);
  assert.equal(esConductor(undefined), false);
});

test("avisa del comprobante solo cuando llega uno nuevo", () => {
  assert.equal(enviaComprobante(null, { comprobanteUrl: "a" }), true);
  assert.equal(enviaComprobante({ comprobanteUrl: "a" }, { comprobanteUrl: "b" }), true);
  assert.equal(enviaComprobante({ comprobanteUrl: "a" }, { comprobanteUrl: "a" }), false);
  assert.equal(enviaComprobante({ comprobanteUrl: "a" }, {}), false);
});

// ── 001-T6: la membresía deja de actuar en modo nuevo (RF-57, D3) ──────

const {
  avisaMembresiaActivada,
  avisoActivacionConductor,
  recordatorioPara,
  siguenMembresias,
} = require("./membresias");

const VIGOR = { entradaEnVigor: { toMillis: () => AHORA - HORA } };
const PRUEBAS = { pruebas: { c1: { toMillis: () => AHORA - HORA } } };

test("membresía activada: avisa hoy, no en modo nuevo (ni en el grupo de prueba)", () => {
  const antes = { membresia: "" };
  const despues = { membresia: "activa", fcmToken: "t" };
  assert.equal(avisaMembresiaActivada(antes, despues, { config: {}, uid: "c1", ahora: AHORA }), true);
  assert.equal(avisaMembresiaActivada(antes, despues, { config: VIGOR, uid: "c1", ahora: AHORA }), false);
  assert.equal(avisaMembresiaActivada(antes, despues, { config: PRUEBAS, uid: "c1", ahora: AHORA }), false);
  assert.equal(avisaMembresiaActivada(antes, despues, { config: PRUEBAS, uid: "otro", ahora: AHORA }), true);
  assert.equal(avisaMembresiaActivada(despues, despues, { config: {}, uid: "c1", ahora: AHORA }), false);
  assert.equal(avisaMembresiaActivada(antes, { membresia: "activa" }, { config: {}, uid: "c1", ahora: AHORA }), false);
});

test("D3: conductor nuevo → 'Nuevo conductor por validar', sin texto de membresía", () => {
  const aviso = avisoActivacionConductor(
    { solicitudConductor: false },
    { solicitudConductor: true, nombre: "Ana" },
    { config: VIGOR, uid: "c1", ahora: AHORA },
  );
  assert.equal(aviso.title, "Nuevo conductor por validar");
  assert.doesNotMatch(`${aviso.title} ${aviso.body}`, /membres|activar|comprobante/i);
  assert.match(aviso.body, /Ana/);
  // También antes de la entrada en vigor y con el doc recién creado.
  assert.equal(
    avisoActivacionConductor(null, { solicitudConductor: true }, { config: {}, uid: "c1", ahora: AHORA }).title,
    "Nuevo conductor por validar",
  );
});

test("comprobante: avisa antes de la entrada en vigor, después no (RF-57)", () => {
  const antes = { solicitudConductor: true };
  const despues = { solicitudConductor: true, comprobanteUrl: "https://x/c.jpg", nombre: "Ana" };
  assert.equal(
    avisoActivacionConductor(antes, despues, { config: {}, uid: "c1", ahora: AHORA }).title,
    "Comprobante recibido",
  );
  assert.equal(avisoActivacionConductor(antes, despues, { config: VIGOR, uid: "c1", ahora: AHORA }), null);
  assert.equal(avisoActivacionConductor(antes, antes, { config: {}, uid: "c1", ahora: AHORA }), null);
});

test("recordatorio: solo a conductores y nunca en modo nuevo", () => {
  const conductor = { rol: "conductor", ...con(AHORA + 2 * HORA) };
  assert.equal(recordatorioPara(conductor, "c1", {}, AHORA).title, "Tu membresía vence hoy");
  assert.equal(recordatorioPara(conductor, "c1", VIGOR, AHORA), null);
  assert.equal(recordatorioPara(conductor, "c1", PRUEBAS, AHORA), null);
  assert.equal(recordatorioPara({ rol: "cliente", ...con(AHORA) }, "c1", {}, AHORA), null);
});

test("vencer membresías: sí antes de la entrada en vigor, no después", () => {
  assert.equal(siguenMembresias({}, AHORA), true);
  assert.equal(siguenMembresias(undefined, AHORA), true);
  assert.equal(siguenMembresias(PRUEBAS, AHORA), true);
  assert.equal(siguenMembresias(VIGOR, AHORA), false);
  assert.equal(siguenMembresias({ entradaEnVigor: { toMillis: () => AHORA + HORA } }, AHORA), true);
});

// ── 001-T13: la membresía se apaga con su fin (D-10b, RF-57) ───────────

const { decidirFinMembresia } = require("./membresias");

const FIN = { finMembresia: { toMillis: () => AHORA - HORA } };

test("con fin de la membresía no se vence, ni se avisa, ni se recuerda (RF-57)", () => {
  assert.equal(siguenMembresias(FIN, AHORA), false);
  assert.equal(siguenMembresias({ finMembresia: { toMillis: () => AHORA + HORA } }, AHORA), true);
  const conductor = { rol: "conductor", ...con(AHORA + 2 * HORA) };
  assert.equal(recordatorioPara(conductor, "c1", FIN, AHORA), null);
  assert.equal(
    avisaMembresiaActivada({ membresia: "" }, { membresia: "activa", fcmToken: "t" }, { config: FIN, uid: "c1", ahora: AHORA }),
    false,
  );
  const antes = { solicitudConductor: true };
  const despues = { solicitudConductor: true, comprobanteUrl: "https://x/c.jpg", nombre: "Ana" };
  assert.equal(avisoActivacionConductor(antes, despues, { config: FIN, uid: "c1", ahora: AHORA }), null);
  // El registro de conductor sigue avisando.
  assert.equal(
    avisoActivacionConductor({ solicitudConductor: false }, { solicitudConductor: true }, { config: FIN, uid: "c1", ahora: AHORA }).title,
    "Nuevo conductor por validar",
  );
});

test("terminarMembresias: escribe una vez; ya hecha o terminada por la comisión no escribe (D-19)", () => {
  assert.deepEqual(decidirFinMembresia(null), { escribir: true });
  assert.deepEqual(decidirFinMembresia({ pruebas: {} }), { escribir: true });
  assert.deepEqual(decidirFinMembresia(FIN), { yaTerminada: true, finMembresia: AHORA - HORA });
  assert.deepEqual(decidirFinMembresia(VIGOR), { yaTerminada: true, porComision: true });
  assert.deepEqual(decidirFinMembresia({ ...FIN, ...VIGOR }), { yaTerminada: true, porComision: true });
});
