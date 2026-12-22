// Transacciones de `asignacion.js` (CA-34) y `terminarMembresias` (CA-52) contra el emulador de Firestore.
// Correr a mano (necesita Java 21 + firebase-tools): cd functions && npm run test:emulador
// No entra en `npm test` (el patrón de `node --test` es `*.test.js`).

const test = require("node:test");
const assert = require("node:assert/strict");
const { initializeApp, getApps } = require("firebase-admin/app");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");

const { aceptar, aceptarOferta, contraofertar, ajustarSaldo } = require("./asignacion");

if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error("Solo contra el emulador (npm run test:emulador).");

// `index.js` inicia la app por defecto (con el proyecto de `emulators:exec`);
// se carga para llamar a `terminarMembresias` tal cual se despliega.
const { terminarMembresias } = require("./index");
if (!getApps().length) initializeApp({ projectId: "demo-ride-asignacion" });
const db = getFirestore();

const RONDAS = 5;
const haceUnaHora = () => Timestamp.fromMillis(Date.now() - 60 * 60 * 1000);

async function limpiar() {
  for (const col of ["solicitudes", "conductores_estado", "usuarios", "conductores_conectados", "config", "sanciones_conductores"]) {
    const snap = await db.collection(col).get();
    await Promise.all(snap.docs.map((d) => db.recursiveDelete(d.ref)));
  }
}

/** Conductor validado del grupo de prueba, con saldo y su primera ya usada. */
async function sembrar(uid, estado = {}) {
  await db.doc("config/comision").set({ pruebas: { [uid]: haceUnaHora() } });
  await db.doc(`conductores_estado/${uid}`).set({
    identidad: "validada",
    saldo: 50000,
    primeraCarreraUsada: "s0",
    fotoAprobadaUrl: "https://aprobada/foto.jpg",
    ...estado,
  });
  await db.doc(`usuarios/${uid}`).set({ nombre: "Ana", foto: "https://usuarios/propuesta.jpg", placa: "ABC123" });
  await db.doc(`conductores_conectados/${uid}`).set({ ubicacion: { lat: 8, lng: -73 } });
}

const solicitud = (id, extra = {}) =>
  db.doc(`solicitudes/${id}`).set({ estado: "buscando", tarifa: { total: 6000 }, cliente: { id: "cli" }, ...extra });

async function asignadasA(uid) {
  const snap = await db.collection("solicitudes").where("conductor.id", "==", uid).where("estado", "==", "asignado").get();
  return snap.docs.map((d) => d.id);
}

test.beforeEach(limpiar);

test("dos aceptaciones simultáneas del mismo conductor dejan una sola asignada (CA-34)", async () => {
  for (let i = 0; i < RONDAS; i++) {
    await limpiar();
    await sembrar("con");
    await Promise.all([solicitud("a"), solicitud("b")]);
    const r = await Promise.allSettled([
      aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 }),
      aceptar(db, "con", { solicitudId: "b", valorVisto: 6000 }),
    ]);
    const asignadas = await asignadasA("con");
    assert.equal(asignadas.length, 1, `ronda ${i}: ${asignadas}`);
    assert.equal(r.filter((x) => x.status === "fulfilled").length, 1);
    const fallo = r.find((x) => x.status === "rejected").reason;
    assert.equal(fallo.details.motivo, "carrera_activa");
    const estado = (await db.doc("conductores_estado/con").get()).data();
    assert.equal(estado.carreraActiva.id, asignadas[0]);
    assert.ok(estado.carreraActiva.asignadaEn instanceof Timestamp, "fecha del servidor (RF-63)");
  }
});

test("una propia y una contraoferta aceptada a la vez dejan una sola asignada (CA-34)", async () => {
  for (let i = 0; i < RONDAS; i++) {
    await limpiar();
    await sembrar("con");
    await solicitud("propia");
    await solicitud("oferta");
    await contraofertar(db, "con", { solicitudId: "oferta", valor: 8000 });
    const r = await Promise.allSettled([
      aceptar(db, "con", { solicitudId: "propia", valorVisto: 6000 }),
      aceptarOferta(db, "cli", { solicitudId: "oferta", conductorId: "con" }),
    ]);
    const asignadas = await asignadasA("con");
    assert.equal(asignadas.length, 1, `ronda ${i}: ${asignadas}`);
    assert.equal(r.filter((x) => x.status === "fulfilled").length, 1);
  }
});

test("aceptar: mismas claves de hoy, foto aprobada, sin presencia", async () => {
  await sembrar("con");
  await solicitud("a");
  assert.deepEqual(await aceptar(db, "con", { solicitudId: "a", valorVisto: 6000, posicion: { lat: 8.2, lng: -73.3 } }),
    { primera: false });
  const s = (await db.doc("solicitudes/a").get()).data();
  assert.equal(s.estado, "asignado");
  assert.equal(s.conductor.foto, "https://aprobada/foto.jpg");
  assert.equal(s.conductor.lat, 8.2);
  assert.ok(s["fecha de aceptacion conductor"] instanceof Timestamp);
  assert.equal(s.contraoferta.estado, "sin_contraoferta");
  assert.equal((await db.doc("conductores_conectados/con").get()).exists, false);
});

test("valor cambiado: no asigna y devuelve el nuevo (RF-55)", async () => {
  await sembrar("con");
  await solicitud("a", { tarifa: { total: 7000 } });
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 }),
    (e) => e.details.motivo === "valor_cambio" && e.details.valorNuevo === 7000);
  assert.equal((await db.doc("solicitudes/a").get()).data().estado, "buscando");
});

test("sin saldo: ni acepta ni contraoferta, y la solicitud sigue abierta (CA-11)", async () => {
  await sembrar("con", { saldo: 2000 });
  await solicitud("a", { tarifa: { total: 25000 } });
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 25000 }),
    (e) => e.details.motivo === "saldo" && e.details.saldoExigido === 2500);
  await assert.rejects(contraofertar(db, "con", { solicitudId: "a", valor: 25000 }),
    (e) => e.details.motivo === "saldo");
  const s = (await db.doc("solicitudes/a").get()).data();
  assert.equal(s.estado, "buscando");
  assert.equal(s.contraofertas, undefined);
});

test("el cliente acepta una oferta de quien ya no tiene saldo: no_disponible, sin decir por qué (RF-17)", async () => {
  await sembrar("con", { saldo: 50000 });
  await solicitud("a");
  await contraofertar(db, "con", { solicitudId: "a", valor: 25000 });
  await db.doc("conductores_estado/con").update({ saldo: 2000 });
  await assert.rejects(aceptarOferta(db, "cli", { solicitudId: "a", conductorId: "con" }),
    (e) => e.details.motivo === "no_disponible" && e.details.saldoExigido === undefined);
  await assert.rejects(aceptarOferta(db, "otro", { solicitudId: "a", conductorId: "con" }),
    (e) => e.code === "permission-denied");
});

test("comisión pendiente: se liquida en la misma transacción al aceptar (RF-68, D-5)", async () => {
  await sembrar("con", {
    saldo: 5000,
    carreraActiva: { id: "vieja", valor: 6000, primera: false, asignadaEn: Timestamp.now(), fallos: 1 },
  });
  await solicitud("vieja", { estado: "completado", conductor: { id: "con" } });
  await solicitud("a");
  await aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 });
  const estado = (await db.doc("conductores_estado/con").get()).data();
  assert.equal(estado.saldo, 4400);
  assert.equal(estado.carreraActiva.id, "a");
  assert.equal(estado.carreraActiva.fallos, 0);
  const mov = (await db.doc("conductores_estado/con/movimientos/comision_vieja").get()).data();
  assert.equal(mov.monto, -600);
  assert.ok(mov.creadoEn instanceof Timestamp);
});

test("carrera en revisión: al aceptar otra se suelta sin cobrar ni tocar el saldo (RF-13, RF-33)", async () => {
  await sembrar("con", {
    saldo: 2500,
    porRevisar: true,
    carreraActiva: { id: "vieja", valor: 6000, primera: false, asignadaEn: Timestamp.now(), fallos: 9, revisar: true },
  });
  await solicitud("vieja", { estado: "completado", conductor: { id: "con" } });
  await solicitud("a");
  await aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 });
  const estado = (await db.doc("conductores_estado/con").get()).data();
  assert.equal(estado.saldo, 2500);
  assert.equal(estado.porRevisar, true);
  assert.equal(estado.carreraActiva.id, "a");
  assert.equal((await db.doc("conductores_estado/con/movimientos/comision_vieja").get()).exists, false);
  const mov = (await db.doc("conductores_estado/con/movimientos/revision_vieja").get()).data();
  assert.equal(mov.monto, 0);
  assert.equal(mov.revisar, true);
});

test("revisión resuelta con un ajuste: al aceptar otra no reaparece ni deja otro registro (RF-33)", async () => {
  await sembrar("con", {
    saldo: 2500,
    porRevisar: true,
    carreraActiva: { id: "vieja", valor: 6000, primera: false, asignadaEn: Timestamp.now(), fallos: 9, revisar: true },
  });
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await solicitud("vieja", { estado: "completado", conductor: { id: "con" } });
  await ajustarSaldo(db, "adm", { conductorId: "con", monto: 0, motivo: "No se cobra", resolverRevision: true });
  let estado = (await db.doc("conductores_estado/con").get()).data();
  assert.equal(estado.porRevisar, false);
  assert.equal(estado.carreraActiva, null);

  await solicitud("a");
  await aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 });
  estado = (await db.doc("conductores_estado/con").get()).data();
  assert.equal(estado.saldo, 2500);
  assert.equal(estado.porRevisar, false);
  assert.equal(estado.carreraActiva.id, "a");
  assert.equal((await db.doc("conductores_estado/con/movimientos/revision_vieja").get()).exists, false);
});

test("revisión resuelta antes de este arreglo (carreraActiva sin soltar): no se vuelve a abrir", async () => {
  await sembrar("con", {
    saldo: 2500,
    porRevisar: false,
    carreraActiva: { id: "vieja", valor: 6000, primera: false, asignadaEn: Timestamp.now(), fallos: 9, revisar: true },
  });
  await solicitud("vieja", { estado: "completado", conductor: { id: "con" } });
  await solicitud("a");
  await aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 });
  const estado = (await db.doc("conductores_estado/con").get()).data();
  assert.equal(estado.saldo, 2500);
  assert.equal(estado.porRevisar, false);
  assert.equal((await db.doc("conductores_estado/con/movimientos/revision_vieja").get()).exists, false);
});

// ── Fase previa (001-T12: D-14, D-15, D-16): sin entrada en vigor ni grupo de prueba ──

/** Conductor de la fase previa: sin `config/comision.pruebas`, con membresía vencida. */
async function sembrarPrevia(uid, estado, perfil = {}) {
  await db.doc("config/comision").set({});
  if (estado) await db.doc(`conductores_estado/${uid}`).set(estado);
  await db.doc(`usuarios/${uid}`).set({
    nombre: "Leo", foto: "https://usuarios/leo.jpg", membresia: "vencida", membresiaVence: haceUnaHora(), ...perfil,
  });
}

test("fase previa: validado con $0 y sin membresía acepta, contraoferta y le aceptan la oferta", async () => {
  await sembrarPrevia("vie", { identidad: "validada", saldo: 0, primeraCarreraUsada: "s0" });
  await solicitud("a", { tarifa: { total: 9000 } });
  assert.deepEqual(await aceptar(db, "vie", { solicitudId: "a", valorVisto: 9000 }), { primera: false });
  const s = (await db.doc("solicitudes/a").get()).data();
  assert.equal(s.estado, "asignado");
  assert.equal(s.conductor.foto, "https://usuarios/leo.jpg", "foto como hoy en la fase previa (002 RF-27)");
  const estado = (await db.doc("conductores_estado/vie").get()).data();
  assert.equal(estado.carreraActiva.id, "a");
  assert.equal(estado.carreraActiva.previa, true);
  assert.equal(estado.carreraActiva.primera, false);
  assert.ok(estado.carreraActiva.asignadaEn instanceof Timestamp);
  assert.equal(estado.saldo, 0);

  // Terminada la primera, contraoferta y el cliente la acepta.
  await db.doc("solicitudes/a").update({ estado: "completado" });
  await solicitud("b");
  await contraofertar(db, "vie", { solicitudId: "b", valor: 8000 });
  await aceptarOferta(db, "cli", { solicitudId: "b", conductorId: "vie" });
  const b = (await db.doc("solicitudes/b").get()).data();
  assert.equal(b.estado, "asignado");
  assert.equal(b.tarifa.total, 8000);
  const despues = (await db.doc("conductores_estado/vie").get()).data();
  assert.equal(despues.carreraActiva.id, "b");
  assert.equal(despues.carreraActiva.previa, true);
  assert.equal(despues.saldo, 0);
  assert.equal(despues.primeraCarreraUsada, "s0");
  assert.equal((await db.doc("conductores_estado/vie/movimientos/comision_a").get()).exists, false);
});

test("fase previa: sin la identidad validada se rechaza con identidad y su estado, con o sin membresía (002 CA-25)", async () => {
  const casos = [[null, "sin_validar"], ...["sin_validar", "en_revision", "rechazada", "bloqueada"].map((i) => [i, i])];
  for (const [identidad, esperado] of casos) {
    for (const membresia of [{ membresia: "activa", membresiaVence: Timestamp.fromMillis(Date.now() + 86400000) }, {}]) {
      await limpiar();
      await sembrarPrevia("con", identidad ? { identidad, saldo: 50000 } : null, membresia);
      await solicitud("a");
      const esIdentidad = (e) => e.details.motivo === "identidad" && e.details.identidad === esperado;
      await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 }), esIdentidad, esperado);
      await assert.rejects(contraofertar(db, "con", { solicitudId: "a", valor: 8000 }), esIdentidad, esperado);
      const s = (await db.doc("solicitudes/a").get()).data();
      assert.equal(s.estado, "buscando");
      assert.equal(s.contraofertas, undefined);
    }
  }
});

test("fase previa: deshabilitado solo en usuarios o pausa solo en sanciones → no_habilitado", async () => {
  await sembrarPrevia("con", { identidad: "validada", saldo: 0 }, { deshabilitado: true });
  await solicitud("a");
  const noHabilitado = (e) => e.details.motivo === "no_habilitado";
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 }), noHabilitado);
  await assert.rejects(contraofertar(db, "con", { solicitudId: "a", valor: 8000 }), noHabilitado);

  await limpiar();
  await sembrarPrevia("con", { identidad: "validada", saldo: 0 });
  await db.doc("sanciones_conductores/con").set({ bloqueadoHasta: Timestamp.fromMillis(Date.now() + 60 * 60 * 1000) });
  await solicitud("a");
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 }), noHabilitado);
  await assert.rejects(contraofertar(db, "con", { solicitudId: "a", valor: 8000 }), noHabilitado);
});

test("fase previa: valor cambiado y otra carrera activa se rechazan (RF-55, RF-56)", async () => {
  await sembrarPrevia("con", { identidad: "validada", saldo: 0 });
  await solicitud("a", { tarifa: { total: 7000 } });
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 }),
    (e) => e.details.motivo === "valor_cambio" && e.details.valorNuevo === 7000);
  // Asignada antes de esta versión (sin `carreraActiva`): la encuentra la consulta.
  await solicitud("vieja", { estado: "en ruta", conductor: { id: "con" } });
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 7000 }),
    (e) => e.details.motivo === "carrera_activa");
});

test("fase previa: el cliente acepta la oferta de un conductor que ya no está validado → no_disponible", async () => {
  await sembrarPrevia("con", { identidad: "validada", saldo: 0 });
  await solicitud("a");
  await contraofertar(db, "con", { solicitudId: "a", valor: 8000 });
  await db.doc("conductores_estado/con").update({ identidad: "en_revision" });
  await assert.rejects(aceptarOferta(db, "cli", { solicitudId: "a", conductorId: "con" }),
    (e) => e.details.motivo === "no_disponible" && e.details.identidad === undefined);
  assert.equal((await db.doc("solicitudes/a").get()).data().estado, "buscando");
});

test("fase previa: dos aceptaciones simultáneas del mismo conductor dejan una sola asignada (CA-34)", async () => {
  for (let i = 0; i < RONDAS; i++) {
    await limpiar();
    await sembrarPrevia("con", { identidad: "validada", saldo: 0, primeraCarreraUsada: "s0" });
    await Promise.all([solicitud("a"), solicitud("b")]);
    const r = await Promise.allSettled([
      aceptar(db, "con", { solicitudId: "a", valorVisto: 6000 }),
      aceptar(db, "con", { solicitudId: "b", valorVisto: 6000 }),
    ]);
    const asignadas = await asignadasA("con");
    assert.equal(asignadas.length, 1, `ronda ${i}: ${asignadas}`);
    assert.equal(r.filter((x) => x.status === "fulfilled").length, 1);
    assert.equal(r.find((x) => x.status === "rejected").reason.details.motivo, "carrera_activa");
    const estado = (await db.doc("conductores_estado/con").get()).data();
    assert.equal(estado.carreraActiva.id, asignadas[0]);
    assert.equal(estado.carreraActiva.previa, true);
  }
});

// "Terminar membresías" (D-19, RF-72, CA-52): la función invocable entera.
const llamarTerminar = (uid) => terminarMembresias.run({ auth: uid ? { uid } : undefined, data: {} });
const finMembresia = async () => (await db.doc("config/comision").get()).get("finMembresia");

test("terminarMembresias: un conductor, un cliente o sin sesión no pueden (CA-52)", async () => {
  await db.doc("usuarios/con").set({ rol: "conductor" });
  await db.doc("usuarios/cli").set({ rol: "cliente" });
  await db.doc("usuarios/falso").set({ role: "admin" });
  for (const uid of ["con", "cli", "falso"]) {
    await assert.rejects(llamarTerminar(uid), (e) => e.code === "permission-denied", uid);
  }
  await assert.rejects(llamarTerminar(null), (e) => e.code === "unauthenticated");
  assert.equal(await finMembresia(), undefined);
});

test("terminarMembresias: un admin la registra una sola vez, aunque llamen dos a la vez (CA-52)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("usuarios/adm2").set({ rol: "administrador" });
  await db.doc("config/comision").set({ pruebas: {} });
  const r = await Promise.all([llamarTerminar("adm"), llamarTerminar("adm2")]);
  const fin = await finMembresia();
  assert.ok(fin, "escribe finMembresia");
  const primera = r.find((x) => x.yaTerminada === false);
  const segunda = r.find((x) => x.yaTerminada === true);
  assert.ok(primera && segunda, JSON.stringify(r));
  assert.equal(primera.finMembresia, fin.toMillis());
  assert.equal(segunda.finMembresia, fin.toMillis());

  const otra = await llamarTerminar("adm");
  assert.deepEqual(otra, { yaTerminada: true, finMembresia: fin.toMillis() });
  assert.equal((await finMembresia()).toMillis(), fin.toMillis());
  assert.deepEqual((await db.doc("config/comision").get()).get("pruebas"), {});
});

test("terminarMembresias: con la entrada en vigor no escribe nada (CA-52)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("config/comision").set({ entradaEnVigor: haceUnaHora() });
  assert.deepEqual(await llamarTerminar("adm"), { yaTerminada: true, porComision: true });
  assert.equal(await finMembresia(), undefined);
});
