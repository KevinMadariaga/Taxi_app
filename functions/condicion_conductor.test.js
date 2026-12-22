// Correr: cd functions && node --test

const test = require("node:test");
const assert = require("node:assert/strict");

const {
  modoNuevo,
  desde,
  puedeRecibir,
  valorPactado,
  comision,
  saldoExigido,
  puedeAceptar,
  CASOS,
} = require("./condicion_conductor");

const AHORA = Date.UTC(2026, 11, 21, 15);
const HORA = 60 * 60 * 1000;
const ts = (ms) => ({ toMillis: () => ms });
const validado = (extra = {}) => ({ identidad: "validada", saldo: 0, ...extra });

test("entrada en vigor: modo nuevo desde ese instante para todos", () => {
  const config = { entradaEnVigor: ts(AHORA - HORA) };
  assert.equal(modoNuevo(config, "a", AHORA), true);
  assert.equal(modoNuevo(config, "a", AHORA - 2 * HORA), false);
  assert.equal(desde(config, "a"), AHORA - HORA);
});

test("sin entrada en vigor: solo el grupo de prueba, desde su fecha", () => {
  const config = { pruebas: { p: ts(AHORA - HORA) } };
  assert.equal(modoNuevo(config, "p", AHORA), true);
  assert.equal(modoNuevo(config, "otro", AHORA), false);
  assert.equal(modoNuevo(undefined, "p", AHORA), false);
  assert.equal(desde(config, "otro"), null);
});

test("con las dos fechas vale la más antigua", () => {
  const config = { entradaEnVigor: ts(AHORA), pruebas: { p: ts(AHORA - HORA) } };
  assert.equal(desde(config, "p"), AHORA - HORA);
  assert.equal(desde(config, "x"), AHORA);
});

test("puede recibir: validado, no deshabilitado y sin pausa vigente; el saldo no cuenta", () => {
  assert.equal(puedeRecibir(validado({ saldo: 0 }), AHORA), true);
  assert.equal(puedeRecibir(validado({ pausadoHasta: ts(AHORA - 1) }), AHORA), true);
  assert.equal(puedeRecibir(validado({ pausadoHasta: ts(AHORA + HORA) }), AHORA), false);
  assert.equal(puedeRecibir(validado({ deshabilitado: true }), AHORA), false);
  for (const identidad of ["sin_validar", "en_revision", "rechazada", "bloqueada", undefined]) {
    assert.equal(puedeRecibir({ identidad, saldo: 50000 }, AHORA), false, identidad);
  }
  assert.equal(puedeRecibir(undefined, AHORA), false);
});

test("valor pactado: el original de la penalización, si no tarifa.total", () => {
  assert.equal(valorPactado({ tarifa: { total: 6000 } }), 6000);
  // Contraoferta aceptada: tarifa.total ya es el valor de la contraoferta.
  assert.equal(valorPactado({ tarifa: { total: 8000 } }), 8000);
  const sube = { tarifa: { total: 11000 }, ajustePenalizacion: { valorOriginal: 10000, valor: 1000 } };
  const baja = { tarifa: { total: 9000 }, ajustePenalizacion: { valorOriginal: 10000, valor: -1000 } };
  assert.equal(valorPactado(sube), 10000);
  assert.equal(valorPactado(baja), 10000);
  assert.equal(valorPactado({ tarifa: { total: "6500" } }), 6500);
  assert.equal(valorPactado({}), null);
  assert.equal(valorPactado({ tarifa: { total: 0 } }), null);
});

test("comisión del 10 % al peso, mitades hacia arriba (CA-2, CA-3, CA-4)", () => {
  assert.equal(comision(6000), 600);
  assert.equal(comision(6550), 655);
  assert.equal(comision(6555), 656);
  assert.equal(comision(8000), 800);
  assert.equal(comision(10000), 1000);
});

test("saldo exigido: el mayor entre $2.000 y la comisión", () => {
  assert.equal(saldoExigido(6000), 2000);
  assert.equal(saldoExigido(20000), 2000);
  assert.equal(saldoExigido(25000), 2500);
});

test("con $2.000 una de $25.000 no se acepta; con $2.500 sí", () => {
  const ya = { primeraCarreraUsada: "s0" };
  const r = puedeAceptar(validado({ ...ya, saldo: 2000 }), 25000, AHORA);
  assert.deepEqual(r, { ok: false, motivo: "saldo", saldoExigido: 2500, saldoDisponible: 2000 });
  assert.equal(puedeAceptar(validado({ ...ya, saldo: 2500 }), 25000, AHORA).ok, true);
  assert.equal(puedeAceptar(validado({ ...ya, saldo: 1999 }), 6000, AHORA).motivo, "saldo");
  assert.equal(puedeAceptar(validado({ ...ya, saldo: 2000 }), 6000, AHORA).ok, true);
});

test("primera carrera: acepta sin saldo, pero no sin lo demás", () => {
  assert.equal(puedeAceptar(validado({ saldo: 0 }), 25000, AHORA).ok, true);
  assert.equal(
    puedeAceptar(validado({ saldo: 0, deshabilitado: true }), 6000, AHORA).motivo,
    "no_habilitado",
  );
  assert.equal(puedeAceptar({ identidad: "en_revision" }, 6000, AHORA).motivo, "no_habilitado");
});

test("carrera gratis de un cliente: comisión $0, exige $2.000 fuera de la primera (CA-28)", () => {
  const ya = { primeraCarreraUsada: "s0" };
  assert.equal(puedeAceptar(validado({ ...ya, saldo: 1999 }), 30000, AHORA, { gratis: true }).ok, false);
  const r = puedeAceptar(validado({ ...ya, saldo: 2000 }), 30000, AHORA, { gratis: true });
  assert.equal(r.ok, true);
  assert.equal(r.saldoExigido, 2000);
});

test("otra carrera activa: no acepta (RF-56)", () => {
  const estado = validado({ saldo: 50000, carreraActiva: { id: "s1", valor: 6000, primera: false } });
  for (const e of ["asignado", "en espera", "en camino", "en ruta"]) {
    assert.equal(puedeAceptar(estado, 6000, AHORA, { estadoCarreraActiva: e }).motivo, "carrera_activa");
  }
});

test("RF-68: completada sin cobrar resta su comisión y gasta la primera", () => {
  const conPendiente = (extra) =>
    validado({ carreraActiva: { id: "s1", valor: 6000, primera: false }, ...extra });
  const op = { estadoCarreraActiva: "completado" };
  const r = puedeAceptar(conPendiente({ saldo: 2500, primeraCarreraUsada: "s0" }), 6000, AHORA, op);
  assert.deepEqual(r, { ok: false, motivo: "saldo", saldoExigido: 2000, saldoDisponible: 1900 });
  assert.equal(puedeAceptar(conPendiente({ saldo: 2600, primeraCarreraUsada: "s0" }), 6000, AHORA, op).ok, true);

  // La pendiente era su primera: la primera cuenta como gastada y no resta comisión.
  const primera = validado({ saldo: 0, carreraActiva: { id: "s1", valor: 6000, primera: true } });
  const p = puedeAceptar(primera, 6000, AHORA, op);
  assert.deepEqual(p, { ok: false, motivo: "saldo", saldoExigido: 2000, saldoDisponible: 0 });
});

test("RF-68: cancelada o sin respuesta no resta y la primera sigue disponible", () => {
  for (const e of ["cancelado", "sin respuesta", null]) {
    const estado = validado({ saldo: 0, carreraActiva: { id: "s1", valor: 6000, primera: true } });
    assert.equal(puedeAceptar(estado, 25000, AHORA, { estadoCarreraActiva: e }).ok, true, String(e));
  }
});

test("la comisión pendiente no deja el saldo disponible negativo", () => {
  const estado = validado({
    saldo: 300,
    primeraCarreraUsada: "s0",
    carreraActiva: { id: "s1", valor: 6000, primera: false },
  });
  assert.equal(puedeAceptar(estado, 6000, AHORA, { estadoCarreraActiva: "completado" }).saldoDisponible, 0);
});

test("CASOS: la tabla compartida con rules-tests coincide con la condición", () => {
  assert.ok(CASOS.length >= 15);
  const vistos = new Set();
  for (const c of CASOS) {
    assert.ok(!vistos.has(c.nombre), `nombre repetido: ${c.nombre}`);
    vistos.add(c.nombre);
    const estado = c.estado(AHORA);
    assert.equal(puedeRecibir(estado, AHORA), c.recibir, c.nombre);
    const r = puedeAceptar(estado, c.valor, AHORA, c.opciones);
    assert.equal(r.ok, c.aceptar, c.nombre);
    assert.equal(r.motivo, c.motivo, c.nombre);
    if (!c.recibir) assert.equal(c.aceptar, false, c.nombre);
  }
});
