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
