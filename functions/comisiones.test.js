// Correr: cd functions && node --test

const test = require("node:test");
const assert = require("node:assert/strict");

const {
  calcularCobro,
  liquidar,
  liberarEnRevision,
  cerrarRevision,
  acreditarRecarga,
  ajuste,
  debeSalir,
  pierdeRecibir,
  presenciasAQuitar,
} = require("./comisiones");

const VIGOR = Date.UTC(2026, 11, 21, 15);
const HORA = 60 * 60 * 1000;
const ts = (ms) => ({ toMillis: () => ms });

/** Estado del conductor con la carrera `s1` asignada a la hora dada. */
const conCarrera = (extra = {}, asignadaEn = VIGOR + HORA) => ({
  identidad: "validada",
  activadoEn: ts(VIGOR - HORA),
  saldo: 10000,
  primeraCarreraUsada: "s0",
  carreraActiva: { id: "s1", valor: 12000, primera: false, asignadaEn: ts(asignadaEn) },
  ...extra,
});
const carrera = (total, extra = {}) => ({ id: "s1", tarifa: { total }, ...extra });

test("descuenta el 5 % y deja el saldo (CA-2)", () => {
  const r = calcularCobro(conCarrera(), carrera(12000), { desde: VIGOR });
  assert.equal(r.id, "comision_s1");
  assert.deepEqual(r.movimiento, {
    tipo: "comision",
    monto: -600,
    saldoResultante: 9400,
    solicitudId: "s1",
    valorCarrera: 12000,
    porcentaje: 5,
    asumidoPorRide: 0,
  });
  assert.deepEqual(r.cambios, { saldo: 9400, carreraActiva: null });
  assert.equal(calcularCobro(conCarrera(), carrera(13100), { desde: VIGOR }).movimiento.monto, -655);
  assert.equal(calcularCobro(conCarrera(), carrera(13110), { desde: VIGOR }).movimiento.monto, -656);
});

test("contraoferta de $16.000 sobre una de $12.000 descuenta $800 (CA-3)", () => {
  const r = calcularCobro(conCarrera(), carrera(16000, { valorServicioPropuesto: 16000 }), { desde: VIGOR });
  assert.equal(r.movimiento.monto, -800);
});

test("con penalización, sobre el valor pactado (CA-4)", () => {
  for (const [total, valor] of [[11000, 1000], [9000, -1000]]) {
    const s = carrera(total, { ajustePenalizacion: { valorOriginal: 20000, valor } });
    const r = calcularCobro(conCarrera(), s, { desde: VIGOR });
    assert.equal(r.movimiento.monto, -1000);
    assert.equal(r.movimiento.valorCarrera, 20000);
  }
});

test("bajo el mínimo termina normal y lo que queda se conserva (CA-13)", () => {
  const r = calcularCobro(conCarrera({ saldo: 2300 }), carrera(12000), { desde: VIGOR });
  assert.equal(r.cambios.saldo, 1700);
});

test("comisión mayor que el saldo: queda en $0 y Ride asume el resto (CA-14)", () => {
  const r = calcularCobro(conCarrera({ saldo: 2000 }), carrera(50000), { desde: VIGOR });
  assert.equal(r.movimiento.monto, -2000);
  assert.equal(r.movimiento.asumidoPorRide, 500);
  assert.equal(r.cambios.saldo, 0);
});

test("primera carrera: $0 registrado y la primera queda gastada", () => {
  const r = calcularCobro(conCarrera({ saldo: 0, primeraCarreraUsada: null }), carrera(12000), { desde: VIGOR });
  assert.equal(r.id, "comision_s1");
  assert.equal(r.movimiento.tipo, "primera_carrera");
  assert.equal(r.movimiento.monto, 0);
  assert.equal(r.movimiento.saldoResultante, 0);
  assert.deepEqual(r.cambios, { saldo: 0, primeraCarreraUsada: "s1", carreraActiva: null });
});

test("carrera gratis de un cliente: sin comisión (RF-12)", () => {
  const r = calcularCobro(conCarrera(), carrera(12000), { desde: VIGOR, gratis: true });
  assert.equal(r.movimiento.monto, 0);
  assert.equal(r.cambios.saldo, 10000);
});

test("asignada antes de la entrada en vigor o sin fecha del servidor: ni cobro ni primera (RF-44)", () => {
  const nueva = { saldo: 0, primeraCarreraUsada: null };
  assert.equal(calcularCobro(conCarrera(nueva, VIGOR - 1), carrera(12000), { desde: VIGOR }), null);
  assert.equal(calcularCobro(conCarrera(nueva), carrera(12000), { desde: null }), null);
  assert.equal(calcularCobro({ ...conCarrera(nueva), carreraActiva: null }, carrera(12000), { desde: VIGOR }), null);
  const otra = { ...conCarrera(nueva), carreraActiva: { id: "s9", asignadaEn: ts(VIGOR + HORA) } };
  assert.equal(calcularCobro(otra, carrera(12000), { desde: VIGOR }), null);
});

test("sin valor pactado ($0, ausente o ilegible): comisión $0 y para revisión", () => {
  for (const s of [{ id: "s1" }, carrera(0), carrera("abc")]) {
    const r = calcularCobro(conCarrera(), s, { desde: VIGOR });
    assert.equal(r.id, "comision_s1");
    assert.equal(r.movimiento.tipo, "comision");
    assert.equal(r.movimiento.monto, 0);
    assert.equal(r.movimiento.valorCarrera, null);
    assert.equal(r.movimiento.revisar, true);
    assert.deepEqual(r.cambios, { saldo: 10000, carreraActiva: null, porRevisar: true });
  }
  // También gasta la primera: la carrera se completó.
  const p = calcularCobro(conCarrera({ primeraCarreraUsada: null }), { id: "s1" }, { desde: VIGOR });
  assert.equal(p.movimiento.tipo, "primera_carrera");
  assert.equal(p.cambios.primeraCarreraUsada, "s1");
});

const liquidarS1 = (estado, estadoSolicitud, extra = {}) =>
  liquidar(estado, carrera(12000), { estadoSolicitud, cobrado: false, desde: VIGOR, ...extra });

test("liquidar: completada cobra con el id de la carrera (CA-5)", () => {
  const r = liquidarS1(conCarrera(), "completado");
  assert.deepEqual(r.movimiento.id, "comision_s1");
  assert.equal(r.movimiento.datos.monto, -600);
  assert.deepEqual(r.cambios, { saldo: 9400, carreraActiva: null });
});

test("liquidar: cobro repetido = un solo movimiento (CA-5, RF-9)", () => {
  // El movimiento ya existe: solo se suelta la carrera, sin tocar el saldo.
  assert.deepEqual(liquidarS1(conCarrera(), "completado", { cobrado: true }),
    { movimiento: null, cambios: { carreraActiva: null } });
  // Ya liquidada: `carreraActiva` quedó en null y no hay nada que hacer.
  assert.equal(liquidarS1({ ...conCarrera(), saldo: 9400, carreraActiva: null }, "completado"), null);
});

test("liquidar: sin `carreraActiva` de esa carrera = sin cobro (RF-44)", () => {
  assert.equal(liquidarS1({ saldo: 10000 }, "completado"), null);
  assert.equal(liquidarS1(undefined, "completado"), null);
  const otra = conCarrera({ carreraActiva: { id: "s9", valor: 12000, asignadaEn: ts(VIGOR + HORA) } });
  assert.equal(liquidarS1(otra, "completado"), null);
});

test("liquidar: asignada antes de la entrada en vigor = suelta la carrera sin cobrar ni gastar la primera (RF-44)", () => {
  const r = liquidarS1(conCarrera({ primeraCarreraUsada: null }, VIGOR - 1), "completado");
  assert.deepEqual(r, { movimiento: null, cambios: { carreraActiva: null } });
});

test("liquidar: cancelada, sin respuesta o borrada = saldo igual y primera disponible (CA-8)", () => {
  for (const estado of ["cancelado", "sin respuesta", null]) {
    assert.deepEqual(liquidarS1(conCarrera({ primeraCarreraUsada: null }), estado),
      { movimiento: null, cambios: { carreraActiva: null } });
  }
});

test("liquidar: en curso no se toca (RF-20)", () => {
  for (const estado of ["asignado", "en espera", "en camino", "en ruta", "raro"]) {
    assert.equal(liquidarS1(conCarrera(), estado), null);
  }
});

test("primera carrera desde el cambio sin comisión y la segunda con comisión (CA-7)", () => {
  const primera = liquidarS1(conCarrera({ primeraCarreraUsada: null, saldo: 0 }), "completado");
  assert.equal(primera.movimiento.datos.monto, 0);
  assert.equal(primera.cambios.primeraCarreraUsada, "s1");
  // Recarga $5.000 y le asignan otra (mismo id `s1` para reusar `carrera`).
  const despues = { ...primera.cambios, saldo: 5000,
    carreraActiva: { id: "s1", valor: 12000, asignadaEn: ts(VIGOR + 2 * HORA) } };
  assert.equal(liquidarS1(despues, "completado").movimiento.datos.monto, -600);
});

test("recarga: suma el saldo con id por referencia", () => {
  const r = acreditarRecarga({ saldo: 2300 }, { referencia: "R1", saldo: 10000 });
  assert.equal(r.saldo, 12300);
  assert.deepEqual(r.movimientos, [
    { id: "recarga_R1", tipo: "recarga", monto: 10000, saldoResultante: 12300, referencia: "R1" },
  ]);
  const b = acreditarRecarga({}, { referencia: "R2", saldo: 20000, bono: 1000 });
  assert.equal(b.saldo, 21000);
  assert.deepEqual(b.movimientos.map((m) => [m.id, m.tipo, m.monto, m.saldoResultante]), [
    ["recarga_R2", "recarga", 20000, 20000],
    ["bono_R2", "bono", 1000, 21000],
  ]);
});

const ADMIN = { rol: "admin" };

test("ajuste: con motivo y sin bajar de $0; el movimiento es lo que cambió", () => {
  assert.deepEqual(ajuste({ saldo: 1000 }, 500, "Error de cobro", ADMIN), {
    saldo: 1500,
    movimiento: { tipo: "ajuste", monto: 500, saldoResultante: 1500, motivo: "Error de cobro" },
  });
  assert.equal(ajuste({ saldo: 1000 }, -3000, "x", ADMIN).movimiento.monto, -1000);
  assert.equal(ajuste({ saldo: 1000 }, -3000, "x", ADMIN).saldo, 0);
  assert.throws(() => ajuste({ saldo: 1000 }, 500, "  ", ADMIN), { code: "invalid-argument" });
  assert.throws(() => ajuste({ saldo: 1000 }, 500, undefined, ADMIN), { code: "invalid-argument" });
  assert.throws(() => ajuste({ saldo: 1000 }, 0, "x", ADMIN), { code: "invalid-argument" });
  assert.throws(() => ajuste({ saldo: 1000 }, 10.5, "x", ADMIN), { code: "invalid-argument" });
});

test("ajuste de un no administrador = error (RF-33)", () => {
  for (const perfil of [undefined, { rol: "conductor" }, { rol: "cliente" }, { role: "admin" }, { tipoUsuario: "admin" }]) {
    assert.throws(() => ajuste({ saldo: 1000 }, 500, "x", perfil), { code: "permission-denied" });
  }
  assert.equal(ajuste({ saldo: 0 }, 500, "x", { rol: "administrador" }).saldo, 500);
});

test("ajuste de $0: solo al resolver una revisión, con motivo, sin mover el saldo", () => {
  assert.deepEqual(ajuste({ saldo: 1000 }, 0, " No se cobra ", ADMIN, true), {
    saldo: 1000,
    movimiento: { tipo: "ajuste", monto: 0, saldoResultante: 1000, motivo: "No se cobra" },
  });
  assert.throws(() => ajuste({ saldo: 1000 }, 0, "x", ADMIN, false), { code: "invalid-argument" });
  assert.throws(() => ajuste({ saldo: 1000 }, 0, "  ", ADMIN, true), { code: "invalid-argument" });
  assert.throws(() => ajuste({ saldo: 1000 }, 0, "x", { rol: "conductor" }, true), { code: "permission-denied" });
});

test("resolver la revisión suelta la carrera completada en revisión y gasta la primera", () => {
  const enRevision = (extra = {}) => conCarrera({
    porRevisar: true,
    carreraActiva: { id: "s1", valor: 12000, primera: false, asignadaEn: ts(VIGOR + HORA), revisar: true },
    ...extra,
  });
  assert.deepEqual(cerrarRevision(enRevision(), "completado"), { porRevisar: false, carreraActiva: null });
  assert.deepEqual(cerrarRevision(enRevision({ primeraCarreraUsada: null }), "completado"),
    { porRevisar: false, carreraActiva: null, primeraCarreraUsada: "s1" });
  // Sin terminar, o sin carrera en revisión, solo se quita la marca.
  assert.deepEqual(cerrarRevision(enRevision(), "en ruta"), { porRevisar: false });
  assert.deepEqual(cerrarRevision(conCarrera({ porRevisar: true }), "completado"), { porRevisar: false });
  assert.deepEqual(cerrarRevision({ porRevisar: true }, null), { porRevisar: false });
});

test("revisión ya resuelta: al liberarla no vuelve a marcar porRevisar ni deja otro registro", () => {
  const estado = conCarrera({
    carreraActiva: { id: "s1", valor: 12000, primera: false, asignadaEn: ts(VIGOR + HORA), revisar: true },
  });
  const pendiente = liberarEnRevision({ ...estado, porRevisar: true }, carrera(12000), { desde: VIGOR });
  assert.equal(pendiente.movimiento.id, "revision_s1");
  assert.equal(pendiente.cambios.porRevisar, true);

  const resuelta = liberarEnRevision({ ...estado, porRevisar: false }, carrera(12000), { desde: VIGOR });
  assert.equal(resuelta.movimiento, null);
  assert.deepEqual(resuelta.cambios, { saldo: 10000, carreraActiva: null });
  const primera = liberarEnRevision({ ...estado, porRevisar: false, primeraCarreraUsada: null }, carrera(12000), { desde: VIGOR });
  assert.equal(primera.cambios.primeraCarreraUsada, "s1");
});

test("ajustes de CA-38: +$3.000 y luego −$5.000 sobre $2.000", () => {
  const suma = ajuste({ saldo: 0 }, 3000, "Compensación", ADMIN);
  assert.equal(suma.saldo, 3000);
  const resta = ajuste({ saldo: 2000 }, -5000, "Corrección", ADMIN);
  assert.equal(resta.saldo, 0);
  assert.equal(resta.movimiento.monto, -2000);
});

// Quién sale del reparto y de la presencia (RF-16, RF-65, RF-66).
const AHORA = VIGOR + HORA;
const VIGENTE = { entradaEnVigor: ts(VIGOR) };

test("debeSalir: en modo nuevo, quien no puede recibir; el saldo no cuenta", () => {
  const validado = { identidad: "validada", activadoEn: ts(VIGOR - HORA), saldo: 0, primeraCarreraUsada: "s0" };
  assert.equal(debeSalir(VIGENTE, "u", validado, AHORA), false);
  assert.equal(debeSalir(VIGENTE, "u", { ...validado, saldo: 1999 }, AHORA), false);
  for (const estado of [
    undefined,
    { identidad: "sin_validar", saldo: 50000 },
    { identidad: "en_revision" },
    { ...validado, deshabilitado: true },
    { ...validado, pausadoHasta: ts(AHORA + HORA) },
    { ...validado, activadoEn: null },
  ]) {
    assert.equal(debeSalir(VIGENTE, "u", estado, AHORA), true);
  }
  assert.equal(debeSalir(VIGENTE, "u", { ...validado, pausadoHasta: ts(AHORA - 1) }, AHORA), false);
});

test("debeSalir: antes de la entrada en vigor nadie sale; el grupo de prueba sí", () => {
  assert.equal(debeSalir({}, "u", undefined, AHORA), false);
  assert.equal(debeSalir(undefined, "u", undefined, AHORA), false);
  assert.equal(debeSalir({ entradaEnVigor: ts(AHORA + HORA) }, "u", undefined, AHORA), false);
  const pruebas = { pruebas: { u: ts(VIGOR) } };
  assert.equal(debeSalir(pruebas, "u", { identidad: "sin_validar" }, AHORA), true);
  assert.equal(debeSalir(pruebas, "otro", { identidad: "sin_validar" }, AHORA), false);
});

test("pierdeRecibir: solo al pasar de poder recibir a no poder (CA-41)", () => {
  const validado = { identidad: "validada", activadoEn: ts(VIGOR - HORA), saldo: 5000 };
  assert.equal(pierdeRecibir(VIGENTE, "u", validado, { ...validado, deshabilitado: true }, AHORA), true);
  assert.equal(pierdeRecibir(VIGENTE, "u", validado, { ...validado, pausadoHasta: ts(AHORA + HORA) }, AHORA), true);
  assert.equal(pierdeRecibir(VIGENTE, "u", validado, { ...validado, identidad: "sin_validar" }, AHORA), true);
  // Le quitan la activación (004 D-1).
  assert.equal(pierdeRecibir(VIGENTE, "u", validado, { ...validado, activadoEn: null }, AHORA), true);
  // Quedarse sin saldo no lo quita (CA-41).
  assert.equal(pierdeRecibir(VIGENTE, "u", validado, { ...validado, saldo: 0 }, AHORA), false);
  // Ya no podía recibir: no hay presencia que quitar.
  assert.equal(pierdeRecibir(VIGENTE, "u", { identidad: "sin_validar" }, { identidad: "en_revision" }, AHORA), false);
  // Antes de la entrada en vigor no se borra nada.
  assert.equal(pierdeRecibir({}, "u", validado, { ...validado, deshabilitado: true }, AHORA), false);
  // Documento borrado.
  assert.equal(pierdeRecibir(VIGENTE, "u", validado, undefined, AHORA), true);
});

test("presenciasAQuitar: conserva la del validado y quita las demás (D-9b, CA-41)", () => {
  const activado = { identidad: "validada", activadoEn: ts(VIGOR - 2 * HORA) };
  const estados = {
    validado: activado,
    sinActivar: { identidad: "validada" },
    revision: { identidad: "en_revision", activadoEn: ts(VIGOR - 2 * HORA) },
    deshabilitado: { ...activado, deshabilitado: true },
    pausa: { ...activado, pausadoHasta: ts(VIGOR + HORA) },
    pausaVencida: { ...activado, pausadoHasta: ts(VIGOR - HORA) },
  };
  // `sinDoc` no tiene `conductores_estado`: cuenta como sin validar.
  assert.deepEqual(presenciasAQuitar(["validado", "revision", "sinDoc"], estados, VIGOR), ["revision", "sinDoc"]);
  // Validado sin activar (004 D-1): también sale.
  assert.deepEqual(presenciasAQuitar(["validado", "sinActivar"], estados, VIGOR), ["sinActivar"]);
  assert.deepEqual(
    presenciasAQuitar(["deshabilitado", "pausa", "pausaVencida"], estados, VIGOR),
    ["deshabilitado", "pausa"],
  );
  assert.deepEqual(presenciasAQuitar([], estados, VIGOR), []);
});

test("con la exigencia de tarjeta encendida sale del reparto y del mapa quien no tiene la marca (004 RF-19, D-21)", () => {
  const exige = { ...VIGENTE, exigirTarjeta: true };
  const validado = { identidad: "validada", activadoEn: ts(VIGOR - HORA) };
  const conMarca = { ...validado, tarjetaEnUso: true };
  assert.equal(debeSalir(exige, "u", validado, AHORA), true);
  assert.equal(debeSalir(exige, "u", conMarca, AHORA), false);
  // Apagada o sin valor: como hoy.
  assert.equal(debeSalir({ ...VIGENTE, exigirTarjeta: false }, "u", validado, AHORA), false);
  assert.equal(debeSalir(VIGENTE, "u", validado, AHORA), false);
  // Perder la marca le quita el nivel solo con la exigencia.
  assert.equal(pierdeRecibir(exige, "u", conMarca, validado, AHORA), true);
  assert.equal(pierdeRecibir(VIGENTE, "u", conMarca, validado, AHORA), false);
  // Al encenderla, las presencias de quien no la tiene.
  const estados = { con: conMarca, sin: validado };
  assert.deepEqual(presenciasAQuitar(["con", "sin"], estados, AHORA, exige), ["sin"]);
  assert.deepEqual(presenciasAQuitar(["con", "sin"], estados, AHORA), []);
});

// ── 001-T6: reintento de la tarea cada 30 min (RF-13, CA-5) ─────────────

const { cobroVencido, PLAZO_COBRO_MS } = require("./comisiones");

test("la tarea liquida una carreraActiva completada que falló antes (CA-5)", () => {
  const estado = conCarrera({ carreraActiva: { ...conCarrera().carreraActiva, fallos: 3 } });
  const r = liquidar(estado, carrera(12000), { estadoSolicitud: "completado", cobrado: false, desde: VIGOR });
  assert.equal(r.movimiento.id, "comision_s1");
  assert.equal(r.cambios.saldo, 9400);
  assert.equal(r.cambios.carreraActiva, null);
});

test("cobro sin aplicar a las 72 h de asignada → porRevisar, una sola vez (RF-13)", () => {
  const asignada = VIGOR + HORA;
  assert.equal(PLAZO_COBRO_MS, 72 * HORA);
  assert.equal(cobroVencido(conCarrera(), asignada + PLAZO_COBRO_MS - 1), false);
  assert.equal(cobroVencido(conCarrera(), asignada + PLAZO_COBRO_MS), true);
  const marcada = conCarrera({ carreraActiva: { ...conCarrera().carreraActiva, revisar: true } });
  assert.equal(cobroVencido(marcada, asignada + PLAZO_COBRO_MS), false);
  assert.equal(cobroVencido(conCarrera({ carreraActiva: null }), asignada + PLAZO_COBRO_MS), false);
  assert.equal(cobroVencido(undefined, asignada + PLAZO_COBRO_MS), false);
});

test("en revisión nunca se cobra sola: ni la tarea ni el disparador (RF-13, RF-33)", () => {
  const revisar = conCarrera({ porRevisar: true, carreraActiva: { ...conCarrera().carreraActiva, revisar: true } });
  assert.equal(liquidar(revisar, carrera(12000), { estadoSolicitud: "completado", cobrado: false, desde: VIGOR }), null);
  // Ya cobrada o cancelada: se suelta como siempre, sin cobrar.
  for (const [estadoSolicitud, cobrado] of [["completado", true], ["cancelado", false]]) {
    const r = liquidar(revisar, carrera(12000), { estadoSolicitud, cobrado, desde: VIGOR });
    assert.deepEqual(r, { movimiento: null, cambios: { carreraActiva: null } });
  }
});

// ── 001-T12: carreras de la fase previa (D-16) ──────────────────────────

test("carrera de la fase previa: liquidarla no cobra ni gasta la primera, ni tras la entrada en vigor", () => {
  const previa = (extra = {}) => conCarrera({
    primeraCarreraUsada: null,
    carreraActiva: { id: "s1", valor: 12000, primera: false, previa: true, asignadaEn: ts(VIGOR + HORA) },
    ...extra,
  });
  // Sin entrada en vigor, o con una anterior a la asignación (reloj del servidor).
  for (const desde of [null, VIGOR]) {
    assert.equal(calcularCobro(previa(), carrera(12000), { desde }), null, String(desde));
    for (const estadoSolicitud of ["completado", "cancelado", "sin respuesta", null]) {
      assert.deepEqual(liquidar(previa(), carrera(12000), { estadoSolicitud, cobrado: false, desde }),
        { movimiento: null, cambios: { carreraActiva: null } }, `${estadoSolicitud} ${desde}`);
    }
    assert.equal(liquidar(previa(), carrera(12000), { estadoSolicitud: "en ruta", cobrado: false, desde }), null);
  }
});

test("carrera de la fase previa: a las 72 h no pasa a revisión", () => {
  const previa = conCarrera({ carreraActiva: { id: "s1", valor: 12000, primera: false, previa: true, asignadaEn: ts(VIGOR) } });
  assert.equal(cobroVencido(previa, VIGOR + PLAZO_COBRO_MS * 2), false);
});
