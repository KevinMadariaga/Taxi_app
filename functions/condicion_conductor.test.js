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
  identidadDe,
  membresiaTerminada,
  cambiosPruebas,
  CASOS,
} = require("./condicion_conductor");
const { puedeRecargar } = require("./wompi");

const AHORA = Date.UTC(2026, 11, 21, 15);
const HORA = 60 * 60 * 1000;
const ts = (ms) => ({ toMillis: () => ms });
const validado = (extra = {}) => ({ identidad: "validada", activadoEn: ts(AHORA - HORA), saldo: 0, ...extra });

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

test("fin de la membresía: finMembresia o entrada en vigor, la primera que llegue (D-10b)", () => {
  assert.equal(membresiaTerminada({ finMembresia: ts(AHORA - HORA) }, AHORA), true);
  assert.equal(membresiaTerminada({ entradaEnVigor: ts(AHORA - HORA) }, AHORA), true);
  assert.equal(membresiaTerminada({ finMembresia: ts(AHORA + HORA), entradaEnVigor: ts(AHORA - HORA) }, AHORA), true);
  assert.equal(membresiaTerminada({ finMembresia: ts(AHORA), entradaEnVigor: ts(AHORA + HORA) }, AHORA), true);
  assert.equal(membresiaTerminada({}, AHORA), false);
  assert.equal(membresiaTerminada(null, AHORA), false);
  // Fecha futura: todavía no terminó.
  assert.equal(membresiaTerminada({ finMembresia: ts(AHORA + HORA) }, AHORA), false);
  assert.equal(membresiaTerminada({ entradaEnVigor: ts(AHORA + HORA) }, AHORA), false);
  // El grupo de prueba no termina la membresía de nadie.
  assert.equal(membresiaTerminada({ pruebas: { p: ts(AHORA - HORA) } }, AHORA), false);
});

test("activación (004 D-1, D-2): validado sin activar o activado sin validar no recibe ni acepta, motivo identidad", () => {
  const sinActivar = { identidad: "validada", saldo: 50000, primeraCarreraUsada: "s0" };
  const sinValidar = { identidad: "en_revision", activadoEn: ts(AHORA - HORA), saldo: 50000 };
  for (const estado of [sinActivar, { ...sinActivar, activadoEn: null }, sinValidar]) {
    assert.equal(puedeRecibir(estado, AHORA), false);
    for (const previa of [false, true]) {
      assert.equal(puedeAceptar(estado, 12000, AHORA, { previa }).motivo, "identidad", JSON.stringify({ estado, previa }));
    }
  }
  // Validado y activado: como hoy.
  assert.equal(puedeRecibir({ ...sinActivar, activadoEn: ts(AHORA - HORA) }, AHORA), true);
  assert.equal(puedeAceptar({ ...sinActivar, activadoEn: ts(AHORA - HORA) }, 12000, AHORA).ok, true);
  // Sin activar y además deshabilitado: el motivo sigue siendo identidad (lo resuelve su registro).
  assert.equal(puedeAceptar({ ...sinActivar, deshabilitado: true }, 12000, AHORA).motivo, "identidad");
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
  assert.equal(valorPactado({ tarifa: { total: 12000 } }), 12000);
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

test("comisión del 5 % al peso, mitades hacia arriba (CA-2, CA-3, CA-4)", () => {
  assert.equal(comision(12000), 600);
  assert.equal(comision(13100), 655);
  assert.equal(comision(13110), 656);
  assert.equal(comision(16000), 800);
  assert.equal(comision(20000), 1000);
});

test("saldo exigido: el mayor entre $2.000 y la comisión", () => {
  assert.equal(saldoExigido(12000), 2000);
  assert.equal(saldoExigido(20000), 2000);
  assert.equal(saldoExigido(50000), 2500);
});

test("con $2.000 una de $50.000 no se acepta; con $2.500 sí", () => {
  const ya = { primeraCarreraUsada: "s0" };
  const r = puedeAceptar(validado({ ...ya, saldo: 2000 }), 50000, AHORA);
  assert.deepEqual(r, { ok: false, motivo: "saldo", saldoExigido: 2500, saldoDisponible: 2000 });
  assert.equal(puedeAceptar(validado({ ...ya, saldo: 2500 }), 50000, AHORA).ok, true);
  assert.equal(puedeAceptar(validado({ ...ya, saldo: 1999 }), 12000, AHORA).motivo, "saldo");
  assert.equal(puedeAceptar(validado({ ...ya, saldo: 2000 }), 12000, AHORA).ok, true);
});

test("primera carrera: acepta sin saldo, pero no sin lo demás", () => {
  assert.equal(puedeAceptar(validado({ saldo: 0 }), 50000, AHORA).ok, true);
  assert.equal(
    puedeAceptar(validado({ saldo: 0, deshabilitado: true }), 12000, AHORA).motivo,
    "no_habilitado",
  );
  assert.equal(puedeAceptar({ identidad: "en_revision" }, 12000, AHORA).motivo, "identidad");
});

test("sin la identidad validada el motivo es identidad, con su estado (D-15)", () => {
  for (const identidad of ["sin_validar", "en_revision", "rechazada", "bloqueada"]) {
    const estado = { identidad, saldo: 50000 };
    assert.equal(puedeAceptar(estado, 12000, AHORA).motivo, "identidad", identidad);
    assert.equal(puedeAceptar(estado, 12000, AHORA, { previa: true }).motivo, "identidad", identidad);
    assert.equal(identidadDe(estado), identidad);
  }
  assert.equal(puedeAceptar(undefined, 12000, AHORA).motivo, "identidad");
  assert.equal(identidadDe(undefined), "sin_validar");
  assert.equal(identidadDe({ saldo: 0 }), "sin_validar");
  // Validado pero deshabilitado o en pausa: sigue siendo no_habilitado.
  assert.equal(puedeAceptar(validado({ deshabilitado: true }), 12000, AHORA).motivo, "no_habilitado");
  assert.equal(puedeAceptar(validado({ pausadoHasta: ts(AHORA + HORA) }), 12000, AHORA, { previa: true }).motivo,
    "no_habilitado");
});

test("fase previa: validado acepta sin saldo; lo demás se revisa igual (D-14)", () => {
  const ya = { primeraCarreraUsada: "s0" };
  const r = puedeAceptar(validado({ ...ya, saldo: 0 }), 50000, AHORA, { previa: true });
  assert.equal(r.ok, true);
  assert.equal(r.motivo, null);
  const activa = validado({ ...ya, carreraActiva: { id: "s1", valor: 12000, primera: false, previa: true } });
  assert.equal(puedeAceptar(activa, 12000, AHORA, { previa: true, estadoCarreraActiva: "en ruta" }).motivo, "carrera_activa");
});

test("pendiente de la fase previa completada: no resta comisión ni gasta la primera (D-16)", () => {
  const op = { estadoCarreraActiva: "completado" };
  const sinPrimera = validado({ saldo: 2000, primeraCarreraUsada: "s0",
    carreraActiva: { id: "s1", valor: 12000, primera: false, previa: true } });
  const r = puedeAceptar(sinPrimera, 12000, AHORA, op);
  assert.deepEqual(r, { ok: true, motivo: null, saldoExigido: 2000, saldoDisponible: 2000 });
  // Su primera carrera sigue disponible después de la entrada en vigor.
  const conPrimera = validado({ saldo: 0, carreraActiva: { id: "s1", valor: 12000, primera: false, previa: true } });
  assert.equal(puedeAceptar(conPrimera, 50000, AHORA, op).ok, true);
});

test("carrera gratis de un cliente: comisión $0, exige $2.000 fuera de la primera (CA-28)", () => {
  const ya = { primeraCarreraUsada: "s0" };
  assert.equal(puedeAceptar(validado({ ...ya, saldo: 1999 }), 30000, AHORA, { gratis: true }).ok, false);
  const r = puedeAceptar(validado({ ...ya, saldo: 2000 }), 30000, AHORA, { gratis: true });
  assert.equal(r.ok, true);
  assert.equal(r.saldoExigido, 2000);
});

test("otra carrera activa: no acepta (RF-56)", () => {
  const estado = validado({ saldo: 50000, carreraActiva: { id: "s1", valor: 12000, primera: false } });
  for (const e of ["asignado", "en espera", "en camino", "en ruta"]) {
    assert.equal(puedeAceptar(estado, 12000, AHORA, { estadoCarreraActiva: e }).motivo, "carrera_activa");
  }
});

test("RF-68: completada sin cobrar resta su comisión y gasta la primera", () => {
  const conPendiente = (extra) =>
    validado({ carreraActiva: { id: "s1", valor: 12000, primera: false }, ...extra });
  const op = { estadoCarreraActiva: "completado" };
  const r = puedeAceptar(conPendiente({ saldo: 2500, primeraCarreraUsada: "s0" }), 12000, AHORA, op);
  assert.deepEqual(r, { ok: false, motivo: "saldo", saldoExigido: 2000, saldoDisponible: 1900 });
  assert.equal(puedeAceptar(conPendiente({ saldo: 2600, primeraCarreraUsada: "s0" }), 12000, AHORA, op).ok, true);

  // La pendiente era su primera: la primera cuenta como gastada y no resta comisión.
  const primera = validado({ saldo: 0, carreraActiva: { id: "s1", valor: 12000, primera: true } });
  const p = puedeAceptar(primera, 12000, AHORA, op);
  assert.deepEqual(p, { ok: false, motivo: "saldo", saldoExigido: 2000, saldoDisponible: 0 });
});

test("RF-68: cancelada o sin respuesta no resta y la primera sigue disponible", () => {
  for (const e of ["cancelado", "sin respuesta", null]) {
    const estado = validado({ saldo: 0, carreraActiva: { id: "s1", valor: 12000, primera: true } });
    assert.equal(puedeAceptar(estado, 50000, AHORA, { estadoCarreraActiva: e }).ok, true, String(e));
  }
});

test("la comisión pendiente no deja el saldo disponible negativo", () => {
  const estado = validado({
    saldo: 300,
    primeraCarreraUsada: "s0",
    carreraActiva: { id: "s1", valor: 12000, primera: false },
  });
  assert.equal(puedeAceptar(estado, 12000, AHORA, { estadoCarreraActiva: "completado" }).saldoDisponible, 0);
});

test("CASOS: la tabla compartida con rules-tests coincide con la condición", () => {
  assert.ok(CASOS.length >= 15);
  assert.ok(CASOS.some((c) => c.nombre === "activado sin validar"));
  assert.ok(CASOS.some((c) => c.nombre === "validado sin activar"));
  assert.ok(CASOS.some((c) => c.motivo === "identidad"));
  assert.ok(CASOS.some((c) => c.estado(AHORA)?.carreraActiva?.previa === true));
  revisarTabla(CASOS);
});

// Recorre una tabla de casos con las mismas comprobaciones (la de `rules-tests` solo mira `recibir`).
function revisarTabla(casos) {
  const vistos = new Set();
  for (const c of casos) {
    assert.ok(!vistos.has(c.nombre), `nombre repetido: ${c.nombre}`);
    vistos.add(c.nombre);
    const estado = c.estado(AHORA);
    const config = c.opciones && c.opciones.config;
    assert.equal(puedeRecibir(estado, AHORA, config), c.recibir, c.nombre);
    const r = puedeAceptar(estado, c.valor, AHORA, c.opciones);
    assert.equal(r.ok, c.aceptar, c.nombre);
    assert.equal(r.motivo, c.motivo, c.nombre);
    assert.equal(typeof c.previa, "boolean", c.nombre);
    assert.equal(puedeAceptar(estado, c.valor, AHORA, { ...c.opciones, previa: true }).ok, c.previa, `${c.nombre} (previa)`);
    if (!c.recibir) assert.equal(c.aceptar || c.previa, false, c.nombre);
    if (c.motivo === "identidad") assert.equal(c.recibir, false, c.nombre);
  }
}

test("CASOS con la tarjeta: exigencia apagada, sin valor y encendida, con y sin la marca (004 RF-19, RF-38, CA-10)", () => {
  const exigencia = (c) => c.opciones && c.opciones.config && c.opciones.config.exigirTarjeta;
  assert.ok(CASOS.some((c) => exigencia(c) === false));
  assert.ok(CASOS.some((c) => c.opciones && c.opciones.config && !("exigirTarjeta" in c.opciones.config)));
  // Encendida sin la marca: ni recibe ni acepta, tampoco en la fase previa (allí las ve por el rol).
  assert.ok(CASOS.some((c) => exigencia(c) === true && !c.recibir && !c.previa && c.motivo === "tarjeta"));
  assert.ok(CASOS.some((c) => exigencia(c) === true && c.recibir && c.aceptar));
  // Solo funciones: con la marca, pero la placa del perfil no es la aprobada.
  assert.ok(CASOS.some((c) => exigencia(c) === true && c.recibir && !c.aceptar && c.motivo === "tarjeta"));
});

test("puedeRecibir y puedeAceptar sin configuración: la exigencia está apagada", () => {
  const sinMarca = validado({ primeraCarreraUsada: "x", saldo: 50000 });
  assert.equal(puedeRecibir(sinMarca, AHORA), true);
  assert.equal(puedeRecibir(sinMarca, AHORA, null), true);
  assert.equal(puedeAceptar(sinMarca, 12000, AHORA).ok, true);
  assert.equal(puedeAceptar(sinMarca, 12000, AHORA, { config: { exigirTarjeta: "si" } }).ok, true);
  // Encendida, sin el perfil (no se pudo comparar la placa): no acepta.
  const conMarca = { ...sinMarca, tarjetaEnUso: true, tarjetas: { moto: { estado: "aprobada", placa: "ABC12D" } } };
  assert.equal(puedeAceptar(conMarca, 12000, AHORA, { config: { exigirTarjeta: true } }).motivo, "tarjeta");
});

test("recargar no exige la tarjeta (004 RF-19, respuesta 21)", () => {
  const config = { entradaEnVigor: ts(AHORA - HORA), exigirTarjeta: true };
  const perfil = { rol: "conductor" };
  assert.deepEqual(puedeRecargar(validado(), perfil, config, "u", AHORA), { ok: true });
  assert.deepEqual(puedeRecargar(validado({ tarjetaEnUso: false }), perfil, config, "u", AHORA), { ok: true });
});

test("cambiosPruebas: copia a `pruebaDesde` lo añadido, cambiado o quitado (D-18, CA-55)", () => {
  const a = ts(AHORA);
  const b = ts(AHORA + HORA);
  // Añadido, cambiado y quitado; el que no cambia no se escribe.
  assert.deepEqual(
    cambiosPruebas({ pruebas: { igual: a, cambia: a, sale: a } }, { pruebas: { igual: ts(AHORA), cambia: b, entra: a } }),
    { cambia: b, entra: a, sale: null },
  );
  // Sin documento antes o después, o sin `pruebas`.
  assert.deepEqual(cambiosPruebas(undefined, { pruebas: { u1: a } }), { u1: a });
  assert.deepEqual(cambiosPruebas({ pruebas: { u1: a } }, undefined), { u1: null });
  assert.deepEqual(cambiosPruebas({ pruebas: { u1: a } }, { iva: 0.19 }), { u1: null });
  // Un valor que no es fecha cuenta como quitado (`desde` tampoco lo cuenta).
  assert.deepEqual(cambiosPruebas({ pruebas: { u1: a } }, { pruebas: { u1: "mañana" } }), { u1: null });
  assert.deepEqual(cambiosPruebas({}, { pruebas: { u1: "mañana" } }), {});
});

test("cambiosPruebas: sin cambios en `pruebas` no hay nada que escribir", () => {
  const p = { u1: ts(AHORA), u2: ts(AHORA - HORA) };
  assert.deepEqual(cambiosPruebas({ pruebas: p, iva: 0.19 }, { pruebas: { ...p }, iva: 0.2 }), {});
  assert.deepEqual(cambiosPruebas(undefined, undefined), {});
  assert.deepEqual(cambiosPruebas({}, { entradaEnVigor: ts(AHORA) }), {});
});
