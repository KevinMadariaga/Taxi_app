// Transacciones de `asignacion.js` (CA-34), `terminarMembresias` (CA-52) y las funciones de la 004
// (llave, "Quitar conductor" y registro) contra el emulador de Firestore.
// Correr a mano (necesita Java 21 + firebase-tools): cd functions && npm run test:emulador
// No entra en `npm test` (el patrón de `node --test` es `*.test.js`).

const test = require("node:test");
const assert = require("node:assert/strict");
const { initializeApp, getApps } = require("firebase-admin/app");
const { getFirestore, Firestore, Timestamp } = require("firebase-admin/firestore");

const { aceptar, aceptarOferta, contraofertar, ajustarSaldo } = require("./asignacion");
const { porConciliar } = require("./wompi");

if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error("Solo contra el emulador (npm run test:emulador).");

// Storage no está en el emulador (`--only firestore`): un bucket en memoria
// que reemplaza a `getStorage()` antes de cargar `index.js`, que lo toma al cargarse.
// `archivos`: nombre → {creado (ms), meta (metadatos propios), contentType}.
const archivos = new Map();
let alMarcar = null; // se llama al poner `registrado` (para simular otra escritura a mitad)
const bucketFalso = {
  name: "demo-bucket",
  file: (name) => ({
    name,
    exists: async () => [archivos.has(name)],
    getMetadata: async () => [{ contentType: "image/jpeg", metadata: { ...(archivos.get(name)?.meta || {}) } }],
    setMetadata: async ({ metadata }) => {
      const f = archivos.get(name);
      if (!f) throw new Error(`No existe ${name}`);
      for (const [k, v] of Object.entries(metadata || {})) v === null ? delete f.meta[k] : (f.meta[k] = v);
      if (alMarcar && metadata && metadata.registrado != null) await alMarcar(name);
    },
    copy: async (destino, { metadata } = {}) => {
      archivos.set(destino.name, { creado: Date.now(), meta: { ...(metadata?.metadata || {}) } });
    },
    delete: async () => {
      archivos.delete(name);
    },
  }),
  getFiles: async ({ prefix }) => [[...archivos.entries()].filter(([n]) => n.startsWith(prefix))
    .map(([n, f]) => ({ name: n, metadata: { timeCreated: new Date(f.creado).toISOString(), metadata: { ...f.meta } } }))],
  deleteFiles: async ({ prefix }) => {
    for (const n of [...archivos.keys()]) if (n.startsWith(prefix)) archivos.delete(n);
  },
};
require("firebase-admin/storage").getStorage = () => ({ bucket: () => bucketFalso });
const subir = (ruta, { creado = Date.now(), meta = {} } = {}) => archivos.set(ruta, { creado, meta: { ...meta } });
const marcado = (ruta) => archivos.get(ruta)?.meta.registrado != null;
const conPrefijo = (prefijo) => [...archivos.keys()].filter((n) => n.startsWith(prefijo));
// Push en memoria, como Storage: `index.js` toma `getMessaging` al cargarse.
const pushes = [];
require("firebase-admin/messaging").getMessaging = () => ({
  send: async (m) => { pushes.push(m); return "id"; },
  sendEachForMulticast: async ({ tokens, ...m }) => {
    for (const token of tokens) pushes.push({ ...m, token });
    return { successCount: tokens.length, responses: tokens.map(() => ({ success: true })) };
  },
});
const pushA = (token) => pushes.filter((m) => m.token === token).map((m) => m.data.body);

// `index.js` inicia la app por defecto (con el proyecto de `emulators:exec`);
// se carga para llamar a `terminarMembresias` tal cual se despliega.
const {
  terminarMembresias,
  cambiarExigenciaClientes,
  quitarConductor,
  registroDecidir,
  onUsuarioConductorCambiado,
  tarjetaEnviar,
  tarjetaDecidir,
  cambiarExigenciaTarjeta,
  identidadDecidir,
  onConfigComisionEscrita,
  tareasCada30Min,
  enviarMensaje,
  onCuentaEliminada,
  onNuevaSolicitudCreada,
  onSolicitudActualizada,
  onPosicionConductor,
  purgarSolicitudesCanceladas,
  cancelarSolicitudesBuscandoInactivas,
} = require("./index");
if (!getApps().length) initializeApp({ projectId: "demo-ride-asignacion" });
const db = getFirestore();

const RONDAS = 5;
const haceUnaHora = () => Timestamp.fromMillis(Date.now() - 60 * 60 * 1000);

async function limpiar() {
  archivos.clear();
  pushes.length = 0;
  alMarcar = null;
  for (const col of ["solicitudes", "conductores_estado", "usuarios", "conductores_conectados", "config", "sanciones_conductores", "administradores", "eventos_procesados", "limites", "recargas"]) {
    const snap = await db.collection(col).get();
    await Promise.all(snap.docs.map((d) => db.recursiveDelete(d.ref)));
  }
}

/** Conductor validado del grupo de prueba, con saldo y su primera ya usada. */
async function sembrar(uid, estado = {}) {
  await db.doc("config/comision").set({ pruebas: { [uid]: haceUnaHora() } });
  await db.doc(`conductores_estado/${uid}`).set({
    identidad: "validada",
    activadoEn: haceUnaHora(),
    saldo: 50000,
    primeraCarreraUsada: "s0",
    fotoAprobadaUrl: "https://aprobada/foto.jpg",
    ...estado,
  });
  await db.doc(`usuarios/${uid}`).set({ nombre: "Ana", foto: "https://usuarios/propuesta.jpg", placa: "ABC123" });
  await db.doc(`conductores_conectados/${uid}`).set({ ubicacion: { lat: 8, lng: -73 } });
}

const solicitud = (id, extra = {}) =>
  db.doc(`solicitudes/${id}`).set({ estado: "buscando", tarifa: { total: 12000 }, cliente: { id: "cli" }, ...extra });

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
      aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 }),
      aceptar(db, "con", { solicitudId: "b", valorVisto: 12000 }),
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
      aceptar(db, "con", { solicitudId: "propia", valorVisto: 12000 }),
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
  assert.deepEqual(await aceptar(db, "con", { solicitudId: "a", valorVisto: 12000, posicion: { lat: 8.2, lng: -73.3 } }),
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
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 }),
    (e) => e.details.motivo === "valor_cambio" && e.details.valorNuevo === 7000);
  assert.equal((await db.doc("solicitudes/a").get()).data().estado, "buscando");
});

test("sin saldo: ni acepta ni contraoferta, y la solicitud sigue abierta (CA-11)", async () => {
  await sembrar("con", { saldo: 2000 });
  await solicitud("a", { tarifa: { total: 50000 } });
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 50000 }),
    (e) => e.details.motivo === "saldo" && e.details.saldoExigido === 2500);
  await assert.rejects(contraofertar(db, "con", { solicitudId: "a", valor: 50000 }),
    (e) => e.details.motivo === "saldo");
  const s = (await db.doc("solicitudes/a").get()).data();
  assert.equal(s.estado, "buscando");
  assert.equal(s.contraofertas, undefined);
});

test("el cliente acepta una oferta de quien ya no tiene saldo: no_disponible, sin decir por qué (RF-17)", async () => {
  await sembrar("con", { saldo: 50000 });
  await solicitud("a");
  await contraofertar(db, "con", { solicitudId: "a", valor: 50000 });
  await db.doc("conductores_estado/con").update({ saldo: 2000 });
  await assert.rejects(aceptarOferta(db, "cli", { solicitudId: "a", conductorId: "con" }),
    (e) => e.details.motivo === "no_disponible" && e.details.saldoExigido === undefined);
  await assert.rejects(aceptarOferta(db, "otro", { solicitudId: "a", conductorId: "con" }),
    (e) => e.code === "permission-denied");
});

test("comisión pendiente: se liquida en la misma transacción al aceptar (RF-68, D-5)", async () => {
  await sembrar("con", {
    saldo: 5000,
    carreraActiva: { id: "vieja", valor: 12000, primera: false, asignadaEn: Timestamp.now(), fallos: 1 },
  });
  await solicitud("vieja", { estado: "completado", conductor: { id: "con" } });
  await solicitud("a");
  await aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 });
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
    carreraActiva: { id: "vieja", valor: 12000, primera: false, asignadaEn: Timestamp.now(), fallos: 9, revisar: true },
  });
  await solicitud("vieja", { estado: "completado", conductor: { id: "con" } });
  await solicitud("a");
  await aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 });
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
    carreraActiva: { id: "vieja", valor: 12000, primera: false, asignadaEn: Timestamp.now(), fallos: 9, revisar: true },
  });
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await solicitud("vieja", { estado: "completado", conductor: { id: "con" } });
  await ajustarSaldo(db, "adm", { conductorId: "con", monto: 0, motivo: "No se cobra", resolverRevision: true });
  let estado = (await db.doc("conductores_estado/con").get()).data();
  assert.equal(estado.porRevisar, false);
  assert.equal(estado.carreraActiva, null);

  await solicitud("a");
  await aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 });
  estado = (await db.doc("conductores_estado/con").get()).data();
  assert.equal(estado.saldo, 2500);
  assert.equal(estado.porRevisar, false);
  assert.equal(estado.carreraActiva.id, "a");
  assert.equal((await db.doc("conductores_estado/con/movimientos/revision_vieja").get()).exists, false);
});

test("ajustarSaldo repetido con el mismo id se aplica una vez; con otro o sin id, otra", async () => {
  await sembrar("con", { saldo: 1000 });
  await db.doc("usuarios/adm").set({ rol: "admin" });
  const datos = { conductorId: "con", monto: 10000, motivo: "Recarga en efectivo", ajusteId: "a1" };
  const saldo = async () => (await db.doc("conductores_estado/con").get()).data().saldo;

  const [uno, dos] = await Promise.all([ajustarSaldo(db, "adm", datos), ajustarSaldo(db, "adm", datos)]);
  // Uno lo aplica y el otro avisa que ya estaba.
  const [aplicado, repetido] = uno.repetido ? [dos, uno] : [uno, dos];
  assert.deepEqual(aplicado, { saldo: 11000, monto: 10000 });
  assert.deepEqual(repetido, { saldo: 11000, monto: 10000, repetido: true });
  assert.equal(await saldo(), 11000);
  await assert.rejects(ajustarSaldo(db, "con", datos), { code: "permission-denied" });

  await ajustarSaldo(db, "adm", { ...datos, ajusteId: "a2" });
  await ajustarSaldo(db, "adm", { ...datos, ajusteId: undefined });
  assert.equal(await saldo(), 31000);
});

test("revisión resuelta antes de este arreglo (carreraActiva sin soltar): no se vuelve a abrir", async () => {
  await sembrar("con", {
    saldo: 2500,
    porRevisar: false,
    carreraActiva: { id: "vieja", valor: 12000, primera: false, asignadaEn: Timestamp.now(), fallos: 9, revisar: true },
  });
  await solicitud("vieja", { estado: "completado", conductor: { id: "con" } });
  await solicitud("a");
  await aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 });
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
  await sembrarPrevia("vie", { identidad: "validada", activadoEn: haceUnaHora(), saldo: 0, primeraCarreraUsada: "s0" });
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
  await db.doc("conductores_conectados/vie").set({ ubicacion: { lat: 8, lng: -73 } });
  await contraofertar(db, "vie", { solicitudId: "b", valor: 8000 });
  await aceptarOferta(db, "cli", { solicitudId: "b", conductorId: "vie" });
  const b = (await db.doc("solicitudes/b").get()).data();
  assert.equal(b.estado, "asignado");
  assert.equal(b.tarifa.total, 8000);
  assert.equal((await db.doc("conductores_conectados/vie").get()).exists, false, "ya no sale disponible");
  const despues = (await db.doc("conductores_estado/vie").get()).data();
  assert.equal(despues.carreraActiva.id, "b");
  assert.equal(despues.carreraActiva.previa, true);
  assert.equal(despues.saldo, 0);
  assert.equal(despues.primeraCarreraUsada, "s0");
  assert.equal((await db.doc("conductores_estado/vie/movimientos/comision_a").get()).exists, false);
});

test("conciliación: las pendientes, y las rechazadas y vencidas de hasta 72 h", async () => {
  const ahora = Date.now();
  const hace = (horas) => Timestamp.fromMillis(ahora - horas * 60 * 60 * 1000);
  const recargas = {
    pendiente: ["pendiente", 1], pendienteVieja: ["pendiente", 100],
    rechazada: ["rechazada", 71], rechazadaVieja: ["rechazada", 73],
    aprobada: ["aprobada", 1], vencida: ["vencida", 3], vencidaVieja: ["vencida", 80],
  };
  for (const [id, [estado, horas]] of Object.entries(recargas)) {
    await db.doc(`recargas/${id}`).set({ estado, creadoEn: hace(horas) });
  }
  const snaps = await Promise.all(porConciliar(db, ahora).map((q) => q.get()));
  assert.deepEqual(snaps.flatMap((s) => s.docs.map((d) => d.id)).sort(), ["pendiente", "pendienteVieja", "rechazada", "vencida"]);
});

test("fase previa: sin la identidad validada se rechaza con identidad y su estado, con o sin membresía (002 CA-25)", async () => {
  const casos = [[null, "sin_validar"], ...["sin_validar", "en_revision", "rechazada", "bloqueada"].map((i) => [i, i])];
  for (const [identidad, esperado] of casos) {
    for (const membresia of [{ membresia: "activa", membresiaVence: Timestamp.fromMillis(Date.now() + 86400000) }, {}]) {
      await limpiar();
      await sembrarPrevia("con", identidad ? { identidad, saldo: 50000 } : null, membresia);
      await solicitud("a");
      const esIdentidad = (e) => e.details.motivo === "identidad" && e.details.identidad === esperado;
      await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 }), esIdentidad, esperado);
      await assert.rejects(contraofertar(db, "con", { solicitudId: "a", valor: 8000 }), esIdentidad, esperado);
      const s = (await db.doc("solicitudes/a").get()).data();
      assert.equal(s.estado, "buscando");
      assert.equal(s.contraofertas, undefined);
    }
  }
});

test("fase previa: deshabilitado solo en usuarios o pausa solo en sanciones → no_habilitado", async () => {
  await sembrarPrevia("con", { identidad: "validada", activadoEn: haceUnaHora(), saldo: 0 }, { deshabilitado: true });
  await solicitud("a");
  const noHabilitado = (e) => e.details.motivo === "no_habilitado";
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 }), noHabilitado);
  await assert.rejects(contraofertar(db, "con", { solicitudId: "a", valor: 8000 }), noHabilitado);

  await limpiar();
  await sembrarPrevia("con", { identidad: "validada", activadoEn: haceUnaHora(), saldo: 0 });
  await db.doc("sanciones_conductores/con").set({ bloqueadoHasta: Timestamp.fromMillis(Date.now() + 60 * 60 * 1000) });
  await solicitud("a");
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 }), noHabilitado);
  await assert.rejects(contraofertar(db, "con", { solicitudId: "a", valor: 8000 }), noHabilitado);
});

test("fase previa: valor cambiado y otra carrera activa se rechazan (RF-55, RF-56)", async () => {
  await sembrarPrevia("con", { identidad: "validada", activadoEn: haceUnaHora(), saldo: 0 });
  await solicitud("a", { tarifa: { total: 7000 } });
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 }),
    (e) => e.details.motivo === "valor_cambio" && e.details.valorNuevo === 7000);
  // Asignada antes de esta versión (sin `carreraActiva`): la encuentra la consulta.
  await solicitud("vieja", { estado: "en ruta", conductor: { id: "con" } });
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 7000 }),
    (e) => e.details.motivo === "carrera_activa");
});

test("fase previa: el cliente acepta la oferta de un conductor que ya no está validado → no_disponible", async () => {
  await sembrarPrevia("con", { identidad: "validada", activadoEn: haceUnaHora(), saldo: 0 });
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
    await sembrarPrevia("con", { identidad: "validada", activadoEn: haceUnaHora(), saldo: 0, primeraCarreraUsada: "s0" });
    await Promise.all([solicitud("a"), solicitud("b")]);
    const r = await Promise.allSettled([
      aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 }),
      aceptar(db, "con", { solicitudId: "b", valorVisto: 12000 }),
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

// --- Spec 004 (T3): invocables de administrador y disparador de `usuarios` ---

const llamar = (fn, uid, data = {}) => fn.run({ auth: uid ? { uid } : undefined, data });
const estadoDe = async (uid) => (await db.doc(`conductores_estado/${uid}`).get()).data();
const perfilDe = async (uid) => (await db.doc(`usuarios/${uid}`).get()).data();

async function sembrarRoles() {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("usuarios/con").set({ rol: "conductor" });
  await db.doc("usuarios/cli").set({ rol: "cliente" });
  await db.doc("usuarios/falso").set({ role: "admin" });
}

test("004: las invocables nuevas rechazan a un no administrador y a quien no tiene sesión (CA-15, CA-24)", async () => {
  await sembrarRoles();
  const casos = [
    [cambiarExigenciaClientes, { encender: true }],
    [quitarConductor, { uid: "con" }],
    [registroDecidir, { uid: "con", decision: "aprobar" }],
    [tarjetaDecidir, { uid: "con", tipo: "moto", envioId: "t1", decision: "aprobar" }],
    [cambiarExigenciaTarjeta, { encender: true }],
  ];
  for (const [fn, data] of casos) {
    for (const uid of ["con", "cli", "falso"]) {
      await assert.rejects(llamar(fn, uid, data), (e) => e.code === "permission-denied", uid);
    }
    await assert.rejects(llamar(fn, null, data), (e) => e.code === "unauthenticated");
  }
  assert.equal((await db.doc("config/clientes").get()).exists, false);
  assert.equal((await db.doc("config/comision").get()).exists, false);
  assert.equal((await perfilDe("con")).rol, "conductor");
});

test("004: la llave la enciende y apaga un admin, con quién y cuándo; sin valor válido no cambia (RF-1 a RF-3)", async () => {
  await sembrarRoles();
  assert.deepEqual(await llamar(cambiarExigenciaClientes, "adm", { encender: true }), { exigirIdentidad: true });
  let llave = (await db.doc("config/clientes").get()).data();
  assert.equal(llave.exigirIdentidad, true);
  assert.equal(llave.cambiadoPor, "adm");
  assert.ok(llave.cambiadoEn instanceof Timestamp);

  await assert.rejects(llamar(cambiarExigenciaClientes, "adm", { encender: "si" }), (e) => e.code === "invalid-argument");
  assert.equal((await db.doc("config/clientes").get()).get("exigirIdentidad"), true);

  await llamar(cambiarExigenciaClientes, "adm", { encender: false });
  llave = (await db.doc("config/clientes").get()).data();
  assert.equal(llave.exigirIdentidad, false);
});

test("004: quitarConductor deja el perfil como hoy y quita activación y registro, sin tocar la identidad (RF-35, CA-24)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("usuarios/con").set({ rol: "conductor", tipoUsuario: "conductor", solicitudConductor: true, membresia: "activa", servicioActivo: true, placa: "ABC123" });
  await db.doc("conductores_estado/con").set({
    identidad: "validada", activadoEn: haceUnaHora(), intentosUsados: 1, fotoAprobadaUrl: "https://aprobada", saldo: 7000,
    registro: { pendiente: true, enviadoEn: haceUnaHora(), origen: "app" },
  });
  assert.deepEqual(await llamar(quitarConductor, "adm", { uid: "con" }), { ok: true });

  const p = await perfilDe("con");
  assert.equal(p.rol, "cliente");
  assert.equal(p.tipoUsuario, "cliente");
  assert.equal(p.solicitudConductor, false);
  assert.equal(p.membresia, "");
  assert.equal(p.servicioActivo, false);
  assert.ok(p.updatedAt instanceof Timestamp);
  assert.equal(p.placa, "ABC123");

  const e = await estadoDe("con");
  assert.equal(e.activadoEn, null);
  assert.equal(e.registro.pendiente, false);
  assert.equal(e.registro.enviadoEn, null, "sin fecha: la app no lo muestra en revisión");
  assert.equal(e.registro.origen, "app", "el resto del registro se conserva");
  assert.equal(e.activacionQuitada.origen, "quitar_conductor");
  assert.equal(e.activacionQuitada.por, "adm");
  assert.ok(e.activacionQuitada.en instanceof Timestamp);
  assert.equal(e.identidad, "validada");
  assert.equal(e.intentosUsados, 1);
  assert.equal(e.fotoAprobadaUrl, "https://aprobada");
  assert.equal(e.saldo, 7000);
});

test("004: quitarConductor que falla no cambia nada, ni el perfil ni la activación (RF-35, CA-24)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  // Sin perfil: la transacción falla entera y la activación sigue.
  await db.doc("conductores_estado/sinperfil").set({ identidad: "validada", activadoEn: haceUnaHora() });
  await assert.rejects(llamar(quitarConductor, "adm", { uid: "sinperfil" }), (e) => e.code === "not-found");
  assert.ok((await estadoDe("sinperfil")).activadoEn);
  assert.equal((await db.doc("usuarios/sinperfil").get()).exists, false);
  await assert.rejects(llamar(quitarConductor, "adm", { uid: "" }), (e) => e.code === "invalid-argument");
});

// Disparador `onUsuarioConductorCambiado`, con el evento que manda Firestore.
const doc = (d) => ({ exists: d != null, data: () => d ?? undefined });
async function escribir(uid, antes, despues) {
  if (despues) await db.doc(`usuarios/${uid}`).set(despues);
  return onUsuarioConductorCambiado.run({ params: { uid }, data: { before: doc(antes), after: doc(despues) } });
}

test("004: disparador, 'Quitar conductor' del panel 1.0.13 quita activación y registro con panel_anterior (CA-29)", async () => {
  const quitar = { rol: "cliente", tipoUsuario: "cliente", solicitudConductor: false, membresia: "", servicioActivo: false };
  const antesDe = [
    { rol: "conductor", tipoUsuario: "conductor", solicitudConductor: true },
    { rol: "conductor", solicitudConductor: true },
    // `tipoUsuario` ya en cliente y `solicitudConductor` en true.
    { rol: "conductor", tipoUsuario: "cliente", solicitudConductor: true },
  ];
  for (const [i, antes] of antesDe.entries()) {
    const uid = `p${i}`;
    await db.doc(`conductores_estado/${uid}`).set({ identidad: "validada", activadoEn: haceUnaHora(), rolCuenta: "conductor" });
    await escribir(uid, antes, quitar);
    const e = await estadoDe(uid);
    assert.equal(e.activadoEn, null, JSON.stringify(antes));
    assert.equal(e.activacionQuitada.origen, "panel_anterior");
    assert.equal(e.activacionQuitada.por, null);
    assert.equal(e.registro.pendiente, false);
    assert.equal(e.identidad, "validada");
    assert.equal(e.rolCuenta, "cliente");
  }
});

test("004: disparador, lo que no es 'Quitar conductor' del panel no quita la activación (CA-29)", async () => {
  const activado = async (uid) => db.doc(`conductores_estado/${uid}`).set({ identidad: "validada", activadoEn: haceUnaHora() });
  const casos = [
    ["modo cliente (solo rol)", { rol: "conductor", tipoUsuario: "conductor", solicitudConductor: true }, { rol: "cliente", tipoUsuario: "conductor", solicitudConductor: true }],
    ["modo cliente con tipoUsuario cliente heredado", { rol: "conductor", tipoUsuario: "cliente", solicitudConductor: false }, { rol: "cliente", tipoUsuario: "cliente", solicitudConductor: false }],
    ["pasar a modo conductor", { rol: "cliente", tipoUsuario: "cliente" }, { rol: "conductor", tipoUsuario: "conductor" }],
    // Riesgo aceptado (R-7): ya en false y ya en cliente, no se detecta.
    ["riesgo aceptado", { rol: "conductor", tipoUsuario: "cliente", solicitudConductor: false }, { rol: "cliente", tipoUsuario: "cliente", solicitudConductor: false, membresia: "" }],
  ];
  for (const [i, [nombre, antes, despues]] of casos.entries()) {
    const uid = `n${i}`;
    await activado(uid);
    await escribir(uid, antes, despues);
    const e = await estadoDe(uid);
    assert.ok(e.activadoEn, nombre);
    assert.equal(e.activacionQuitada, undefined, nombre);
  }
});

test("004: disparador, quitarConductor de la 004 no se registra dos veces (CA-29)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  const antes = { rol: "conductor", tipoUsuario: "conductor", solicitudConductor: true };
  await db.doc("usuarios/con").set(antes);
  await db.doc("conductores_estado/con").set({ identidad: "validada", activadoEn: haceUnaHora() });
  await llamar(quitarConductor, "adm", { uid: "con" });
  const tras = await estadoDe("con");
  await escribir("con", antes, await perfilDe("con"));
  assert.deepEqual((await estadoDe("con")).activacionQuitada, tras.activacionQuitada);
  assert.equal((await estadoDe("con")).activacionQuitada.origen, "quitar_conductor");
});

test("004: disparador, envío del registro y rolCuenta (D-6, D-8, CA-28)", async () => {
  const ser = (at) => ({ rol: "conductor", solicitudConductor: true, solicitudConductorAt: Timestamp.fromMillis(at), placa: "ABC123" });
  // Validada sin activar: queda pendiente (entra en la lista sin fotos).
  await db.doc("conductores_estado/val").set({ identidad: "validada", rolCuenta: "cliente" });
  await escribir("val", { rol: "cliente" }, ser(1000));
  let e = await estadoDe("val");
  assert.equal(e.registro.pendiente, true);
  assert.equal(e.registro.conIdentidad, true);
  assert.ok(e.registro.enviadoEn instanceof Timestamp);
  assert.equal(e.rolCuenta, "conductor");

  // Sin validar: se anota, pero no queda pendiente.
  await escribir("sinval", null, ser(1000));
  e = await estadoDe("sinval");
  assert.equal(e.registro.pendiente, false);
  assert.equal(e.registro.conIdentidad, false);

  // Sin documento de estado, un cambio de rol no lo crea.
  await escribir("solo", { rol: "cliente" }, { rol: "conductor" });
  assert.equal((await db.doc("conductores_estado/solo").get()).exists, false);

  // Una escritura cualquiera (token) no escribe nada.
  await db.doc("conductores_estado/tok").set({ identidad: "validada" });
  await escribir("tok", { rol: "cliente", fcmToken: "a" }, { rol: "cliente", fcmToken: "b" });
  assert.deepEqual(await estadoDe("tok"), { identidad: "validada" });
});

test("004: registro sin fotos, rechazar pone solicitudConductor en false y el disparador no lo toma por el panel (CA-28, CA-29)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  const antes = { rol: "cliente", solicitudConductor: true, placa: "ABC123" };
  await db.doc("usuarios/reg").set(antes);
  await db.doc("conductores_estado/reg").set({ identidad: "validada", intentosUsados: 1, registro: { pendiente: true, enviadoEn: haceUnaHora() } });
  await assert.rejects(llamar(registroDecidir, "adm", { uid: "reg", decision: "rechazar", motivo: " " }), (e) => e.code === "invalid-argument");
  assert.deepEqual(await llamar(registroDecidir, "adm", { uid: "reg", decision: "rechazar", motivo: "Placa ilegible" }), { ok: true });
  const p = await perfilDe("reg");
  assert.equal(p.solicitudConductor, false);
  let e = await estadoDe("reg");
  assert.equal(e.registro.pendiente, false);
  assert.equal(e.registro.rechazo.motivo, "Placa ilegible");
  assert.equal(e.registro.rechazo.por, "adm");
  assert.equal(e.intentosUsados, 1);
  const decisiones = await db.collection("conductores_estado/reg/decisiones").get();
  assert.equal(decisiones.size, 1);
  assert.equal(decisiones.docs[0].get("tipo"), "registro");
  assert.equal(decisiones.docs[0].get("decision"), "rechazar");

  await escribir("reg", antes, p);
  assert.equal((await estadoDe("reg")).activacionQuitada, undefined);

  await assert.rejects(llamar(registroDecidir, "adm", { uid: "reg", decision: "aprobar" }), (e) => e.details?.motivo === "ya_resuelto");
});

test("004: registro sin fotos, aprobar activa y deja solicitudConductor como estaba (RF-33, CA-28)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("usuarios/reg").set({ rol: "conductor", solicitudConductor: true, placa: "ABC123" });
  await db.doc("conductores_estado/reg").set({ identidad: "validada", registro: { pendiente: true } });
  await llamar(registroDecidir, "adm", { uid: "reg", decision: "aprobar" });
  const e = await estadoDe("reg");
  assert.ok(e.activadoEn instanceof Timestamp);
  assert.equal(e.registro.pendiente, false);
  assert.equal(e.registro.decididoPor, "adm");
  assert.equal((await perfilDe("reg")).solicitudConductor, true);
});

// --- Spec 004 (T3 nueva): tarjeta de propiedad (D-18 a D-32) ---

const MOTO = { placa: "abc 12d", modelo: "NKD 125", color: "Negro", foto: "https://usuarios/moto.jpg" };
const fotosTarjeta = (uid, envioId, opciones) => {
  subir(`tarjetas/${uid}/${envioId}/frente.jpg`, opciones);
  subir(`tarjetas/${uid}/${envioId}/reverso.jpg`, opciones);
};
const enRevision = (envioId, extra = {}) => ({
  estado: "en_revision", envioId, placa: "ABC12D", frente: `tarjetas/u/${envioId}/frente.jpg`, reverso: `tarjetas/u/${envioId}/reverso.jpg`,
  enviadoEn: haceUnaHora(), conRegistro: false, rechazo: null, decididoPor: null, decididoEn: null, ...extra,
});
const aprobadaMoto = (envioId = "t0", extra = {}) =>
  ({ ...enRevision(envioId), estado: "aprobada", decididoPor: "adm", decididoEn: haceUnaHora(), ...extra });
/** Fotos de la carpeta [envioId] de "u" y su tarjeta, para las decisiones. */
const conFotos = (envioId) => {
  fotosTarjeta("u", envioId);
  return conPrefijo(`tarjetas/u/${envioId}/`).length;
};

test("004: tarjetaEnviar rechaza sin sesión y a un administrador (CA-35)", async () => {
  await sembrarRoles();
  fotosTarjeta("adm", "t1");
  await assert.rejects(llamar(tarjetaEnviar, null, { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO }),
    (e) => e.code === "unauthenticated");
  await assert.rejects(llamar(tarjetaEnviar, "adm", { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO }),
    (e) => e.details?.motivo === "no_validable");
  assert.equal((await perfilDe("adm")).solicitudConductor, undefined);
  assert.equal((await db.doc("conductores_estado/adm").get()).exists, false);
  assert.equal(marcado("tarjetas/adm/t1/frente.jpg"), false);
});

test("004: tarjetaEnviar sin fotos, con las de otro uid u otro envío, o con otra en revisión no escribe nada (RF-33, CA-28)", async () => {
  const perfil = { rol: "cliente", nombre: "Ana" };
  await db.doc("usuarios/u").set(perfil);
  await db.doc("conductores_estado/u").set({ identidad: "validada" });
  const enviar = () => llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO });

  await assert.rejects(enviar(), (e) => e.details?.motivo === "sin_tarjeta", "sin fotos");
  fotosTarjeta("otro", "t1");
  await assert.rejects(enviar(), (e) => e.details?.motivo === "sin_tarjeta", "fotos de otro uid");
  fotosTarjeta("u", "t9");
  await assert.rejects(enviar(), (e) => e.details?.motivo === "sin_tarjeta", "fotos de otro envío");
  subir("tarjetas/u/t1/frente.jpg");
  await assert.rejects(enviar(), (e) => e.details?.motivo === "sin_tarjeta", "solo el frente");
  assert.deepEqual(await perfilDe("u"), perfil);
  assert.deepEqual(await estadoDe("u"), { identidad: "validada" });

  // Otra en revisión para ese tipo, de un registro (una suelta se reemplazaría).
  subir("tarjetas/u/t1/reverso.jpg");
  await db.doc("conductores_estado/u").set({ identidad: "validada", tarjetas: { moto: enRevision("t0", { conRegistro: true }) } });
  await assert.rejects(enviar(), (e) => e.details?.motivo === "tarjeta_en_revision");
  assert.deepEqual(await perfilDe("u"), perfil);
  assert.equal((await estadoDe("u")).tarjetas.moto.envioId, "t0");
  assert.equal(marcado("tarjetas/u/t1/frente.jpg"), false);
  await assert.rejects(llamar(tarjetaEnviar, "u", { envioId: "../x", tipo: "moto" }), (e) => e.code === "invalid-argument");
});

test("004: tarjetaEnviar que falla en la transacción quita la marca y no escribe nada (D-25)", async () => {
  const perfil = { rol: "cliente" };
  await db.doc("usuarios/u").set(perfil);
  await db.doc("conductores_estado/u").set({ identidad: "validada" });
  fotosTarjeta("u", "t1");
  // Otro registro del mismo tipo llega entre la revisión inicial y la transacción.
  alMarcar = async () => {
    alMarcar = null;
    await db.doc("conductores_estado/u").set({ tarjetas: { moto: enRevision("t2", { conRegistro: true }) } }, { merge: true });
  };
  await assert.rejects(llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO }),
    (e) => e.details?.motivo === "tarjeta_en_revision");
  assert.deepEqual(await perfilDe("u"), perfil);
  assert.equal((await estadoDe("u")).registro, undefined);
  assert.equal(marcado("tarjetas/u/t1/frente.jpg"), false);
  assert.equal(marcado("tarjetas/u/t1/reverso.jpg"), false);
});

test("004: tarjetaEnviar con el registro escribe perfil, registro y tarjeta juntos; el disparador no lo pisa (D-23, D-24)", async () => {
  await db.doc("usuarios/u").set({ rol: "cliente", nombre: "Ana" });
  await db.doc("conductores_estado/u").set({ identidad: "validada" });
  fotosTarjeta("u", "t1");
  const antes = await perfilDe("u");
  assert.deepEqual(await llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO }), { ok: true });

  const p = await perfilDe("u");
  assert.deepEqual(p.vehiculos.moto, { foto: MOTO.foto, placa: "ABC 12D", modelo: "NKD 125", color: "Negro" });
  assert.equal(p.tipoVehiculo, "moto");
  assert.equal(p.placa, "ABC 12D");
  assert.equal(p.rol, "conductor");
  assert.equal(p.solicitudConductor, true);
  assert.equal(p.servicioActivo, false);
  assert.ok(p.solicitudConductorAt instanceof Timestamp);
  assert.equal(p.nombre, "Ana");

  const e = await estadoDe("u");
  assert.equal(e.registro.origen, "app");
  assert.equal(e.registro.tarjeta, "moto");
  assert.equal(e.registro.pendiente, true);
  assert.equal(e.registro.enviadoEn.toMillis(), p.solicitudConductorAt.toMillis());
  assert.equal(e.tarjetas.moto.estado, "en_revision");
  assert.equal(e.tarjetas.moto.conRegistro, true);
  assert.equal(e.tarjetas.moto.placa, "ABC12D");
  assert.equal(e.tarjetaEnUso, false);
  assert.equal(e.tarjetaSueltaDesde, undefined);
  assert.ok(marcado("tarjetas/u/t1/frente.jpg") && marcado("tarjetas/u/t1/reverso.jpg"));

  // El disparador de esa misma escritura no lo vuelve "sin tarjeta".
  await onUsuarioConductorCambiado.run({ params: { uid: "u" }, data: { before: doc(antes), after: doc(p) } });
  const tras = await estadoDe("u");
  assert.equal(tras.registro.origen, "app");
  assert.equal(tras.registro.tarjeta, "moto");

  // El mismo envío repetido no hace nada.
  assert.deepEqual(await llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO }), { ok: true });
});

test("004: tarjetaEnviar con el registro reutiliza la suelta del mismo vehículo, sin fotos nuevas (respuesta 25, CA-38)", async () => {
  await db.doc("usuarios/u").set({ rol: "cliente" });
  const enviadoEn = haceUnaHora();
  await db.doc("conductores_estado/u").set({
    identidad: "validada", tarjetaSueltaDesde: enviadoEn, tarjetas: { moto: enRevision("t1", { enviadoEn }) },
  });
  conFotos("t1");
  assert.deepEqual(await llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO }), { ok: true });
  const e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.estado, "en_revision");
  assert.equal(e.tarjetas.moto.conRegistro, true);
  assert.equal(e.tarjetas.moto.enviadoEn.toMillis(), enviadoEn.toMillis());
  assert.equal(e.tarjetaSueltaDesde, undefined);
  assert.equal(e.registro.tarjeta, "moto");
  assert.equal(e.registro.pendiente, true);
  assert.equal((await perfilDe("u")).rol, "conductor");
  assert.equal(marcado("tarjetas/u/t1/frente.jpg"), false);
  assert.equal(conPrefijo("tarjetas/u/t1/").length, 2);
});

test("004: tarjetaEnviar con la aprobada la reutiliza; aprobar el registro no la toca y avisa que ya recibe (respuesta 25)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("usuarios/u").set({ rol: "cliente", fcmToken: "tok-u" });
  await db.doc("config/comision").set({ exigirTarjeta: true });
  await db.doc("conductores_estado/u").set({ identidad: "validada", tarjetas: { moto: aprobadaMoto("t1") } });
  await llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO });
  let e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.estado, "aprobada");
  assert.equal(e.tarjetaEnUso, true);
  assert.equal(e.registro.tarjeta, "moto");
  await llamar(registroDecidir, "adm", { uid: "u", decision: "aprobar" });
  e = await estadoDe("u");
  assert.ok(e.activadoEn);
  assert.equal(e.tarjetas.moto.estado, "aprobada");
  assert.equal(e.tarjetas.moto.decididoPor, "adm");
  assert.equal((await db.collection("conductores_estado/u/decisiones").where("tipo", "==", "tarjeta").get()).size, 0);
  assert.equal(pushA("tok-u").length, 1);
  assert.doesNotMatch(pushA("tok-u")[0], /Falta/);
});

test("004: tarjetaEnviar con una tarjeta rechazada o de otra placa → tarjeta_cambiada, sin escribir nada", async () => {
  const perfil = { rol: "cliente" };
  await db.doc("usuarios/u").set(perfil);
  for (const tarjeta of [{ ...aprobadaMoto("t1"), estado: "rechazada", frente: null, reverso: null }, enRevision("t1", { placa: "XYZ99Z" })]) {
    const estado = { identidad: "validada", tarjetas: { moto: tarjeta } };
    await db.doc("conductores_estado/u").set(estado);
    await assert.rejects(llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO }),
      (e) => e.details?.motivo === "tarjeta_cambiada" && e.message === "Tu tarjeta de propiedad cambió. Toma las fotos de nuevo.");
    assert.deepEqual(await perfilDe("u"), perfil);
    assert.equal((await estadoDe("u")).registro, undefined);
  }
});

test("004: tarjetaEnviar con el registro y fotos nuevas reemplaza la suelta y borra su carpeta (D-23)", async () => {
  await db.doc("usuarios/u").set({ rol: "cliente" });
  await db.doc("conductores_estado/u").set({ identidad: "validada", tarjetaSueltaDesde: haceUnaHora(), tarjetas: { moto: enRevision("t0") } });
  conFotos("t0");
  fotosTarjeta("u", "t1");
  await llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto", registro: true, vehiculo: MOTO });
  const e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.envioId, "t1");
  assert.equal(e.tarjetas.moto.conRegistro, true);
  assert.equal(e.tarjetaSueltaDesde, undefined);
  assert.deepEqual(conPrefijo("tarjetas/u/t0/"), []);
  assert.ok(marcado("tarjetas/u/t1/frente.jpg"));
});

test("004: disparador, un registro escrito directo en el perfil (1.0.13) queda sin tarjeta (D-24)", async () => {
  await db.doc("conductores_estado/v").set({ identidad: "validada", registro: { origen: "app", tarjeta: "moto", enviadoEn: haceUnaHora() } });
  await escribir("v", { rol: "cliente" }, { rol: "conductor", solicitudConductor: true, solicitudConductorAt: Timestamp.now(), placa: "ABC123" });
  const e = await estadoDe("v");
  assert.equal(e.registro.origen, "perfil");
  assert.equal(e.registro.tarjeta, null);
  assert.equal(e.registro.pendiente, true);
});

test("004: tarjeta suelta, la del vehículo que ya tiene; la aprobada anterior de una placa nueva se borra (RF-40, RF-41)", async () => {
  await db.doc("usuarios/u").set({ rol: "conductor", tipoVehiculo: "moto", placa: "ABC12D", vehiculos: { moto: { placa: "ABC12D", foto: "f", modelo: "Pulsar" } } });
  await db.doc("conductores_estado/u").set({ identidad: "validada", activadoEn: haceUnaHora() });
  fotosTarjeta("u", "t1");
  await llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto" });
  let e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.conRegistro, false);
  assert.equal(e.tarjetas.moto.placa, "ABC12D");
  assert.ok(e.tarjetaSueltaDesde instanceof Timestamp);
  assert.equal(e.registro, undefined);

  // Aprobada; después, placa nueva por "Mis vehículos": la anterior se pierde y sus fotos se borran.
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await llamar(tarjetaDecidir, "adm", { uid: "u", tipo: "moto", envioId: "t1", decision: "aprobar" });
  assert.equal((await estadoDe("u")).tarjetaEnUso, true);
  // Reintento del mismo envío tras una respuesta perdida: no la reemplaza ni borra sus fotos.
  await llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto" });
  e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.estado, "aprobada");
  assert.equal(e.tarjetaEnUso, true);
  assert.equal(conPrefijo("tarjetas/u/t1/").length, 2);
  fotosTarjeta("u", "t2");
  await llamar(tarjetaEnviar, "u", { envioId: "t2", tipo: "moto", vehiculo: { ...MOTO, placa: "XYZ99Z" }, enUso: true });
  e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.envioId, "t2");
  assert.equal(e.tarjetas.moto.estado, "en_revision");
  assert.equal(e.tarjetaEnUso, false);
  assert.equal((await perfilDe("u")).placa, "XYZ99Z");
  assert.deepEqual(conPrefijo("tarjetas/u/t1/"), []);
  assert.equal(conPrefijo("tarjetas/u/t2/").length, 2);
});

test("004: tarjetaDecidir, la tarjeta suelta: vale la primera, motivo obligatorio, sin tocar la identidad (CA-38)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("usuarios/u").set({ rol: "conductor", tipoVehiculo: "moto", placa: "ABC12D" });
  const base = { identidad: "validada", activadoEn: haceUnaHora(), intentosUsados: 1, tarjetaSueltaDesde: haceUnaHora() };
  await db.doc("conductores_estado/u").set({ ...base, tarjetas: { moto: enRevision("t1"), carro: enRevision("c1") } });
  conFotos("t1");

  await assert.rejects(llamar(tarjetaDecidir, "adm", { uid: "u", tipo: "moto", envioId: "t1", decision: "rechazar", motivo: " " }),
    (e) => e.code === "invalid-argument");
  await assert.rejects(llamar(tarjetaDecidir, "adm", { uid: "u", tipo: "moto", envioId: "otro", decision: "aprobar" }),
    (e) => e.details?.motivo === "ya_resuelto");
  await llamar(tarjetaDecidir, "adm", { uid: "u", tipo: "moto", envioId: "t1", decision: "rechazar", motivo: "Ilegible" });
  let e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.estado, "rechazada");
  assert.equal(e.tarjetas.moto.rechazo.motivo, "Ilegible");
  assert.equal(e.tarjetas.moto.frente, null);
  assert.equal(e.tarjetas.carro.estado, "en_revision");
  assert.equal(e.identidad, "validada");
  assert.equal(e.intentosUsados, 1);
  assert.ok(e.activadoEn);
  assert.ok(e.tarjetaSueltaDesde, "queda la del carro");
  assert.deepEqual(conPrefijo("tarjetas/u/t1/"), []);
  await assert.rejects(llamar(tarjetaDecidir, "adm", { uid: "u", tipo: "moto", envioId: "t1", decision: "aprobar" }),
    (e) => e.details?.motivo === "ya_resuelto");

  await llamar(tarjetaDecidir, "adm", { uid: "u", tipo: "carro", envioId: "c1", decision: "aprobar" });
  e = await estadoDe("u");
  assert.equal(e.tarjetas.carro.estado, "aprobada");
  assert.equal(e.tarjetas.carro.decididoPor, "adm");
  assert.equal(e.tarjetaEnUso, false, "el perfil usa la moto");
  assert.equal(e.tarjetaSueltaDesde, undefined);
  const decisiones = (await db.collection("conductores_estado/u/decisiones").get()).docs.map((d) => d.data());
  assert.deepEqual(decisiones.map((d) => [d.tipo, d.vehiculo, d.decision]).sort(),
    [["tarjeta", "carro", "aprobar"], ["tarjeta", "moto", "rechazar"]]);
});

/** Registro con su tarjeta (moto, envío t1) y fotos de identidad en revisión (e1). */
async function sembrarRegistroConTarjeta() {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("usuarios/u").set({
    rol: "conductor", solicitudConductor: true, placa: "ABC12D", tipoVehiculo: "moto", foto: "https://usuarios/u.jpg",
    vehiculos: { moto: { placa: "ABC12D", foto: "f" } },
  });
  await db.doc("conductores_estado/u").set({
    identidad: "en_revision",
    autorizacion: { version: "v", mayorDeEdad: true },
    envio: { id: "e1", referencia: "validaciones/u/e1/referencia.jpg", fotoPerfil: "https://usuarios/u.jpg" },
    registro: { enviadoEn: haceUnaHora(), conIdentidad: false, pendiente: false, origen: "app", tarjeta: "moto" },
    tarjetas: { moto: enRevision("t1", { conRegistro: true }) },
  });
  subir("validaciones/u/e1/referencia.jpg");
  conFotos("t1");
}

test("004: identidadDecidir sin tarjetaVista (panel 1.0.13) activa y deja la tarjeta suelta (D-19, respuesta 23)", async () => {
  await sembrarRegistroConTarjeta();
  const r = await llamar(identidadDecidir, "adm", { conductorId: "u", envioId: "e1", decision: "aprobar" });
  assert.equal(r.activado, true);
  const e = await estadoDe("u");
  assert.ok(e.activadoEn instanceof Timestamp);
  assert.equal(e.tarjetas.moto.estado, "en_revision");
  assert.equal(e.tarjetas.moto.conRegistro, false);
  assert.ok(e.tarjetaSueltaDesde instanceof Timestamp);
  assert.equal(e.tarjetaEnUso, false);
  assert.equal(conPrefijo("tarjetas/u/t1/").length, 2);
});

test("004: identidadDecidir con la tarjeta vista la aprueba con el registro y pone la marca (D-19)", async () => {
  await sembrarRegistroConTarjeta();
  await llamar(identidadDecidir, "adm", { conductorId: "u", envioId: "e1", decision: "aprobar", tarjetaVista: "t1" });
  const e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.estado, "aprobada");
  assert.equal(e.tarjetaEnUso, true);
  const tipos = (await db.collection("conductores_estado/u/decisiones").get()).docs.map((d) => d.get("tipo") ?? "fotos");
  assert.deepEqual(tipos.sort(), ["fotos", "tarjeta"]);
});

test("004: identidadDecidir 'por los datos' rechaza el registro y su tarjeta y borra sus fotos (D-29)", async () => {
  await sembrarRegistroConTarjeta();
  await llamar(identidadDecidir, "adm", { conductorId: "u", envioId: "e1", decision: "rechazar", tipo: "datos", motivo: "Placa ilegible" });
  const e = await estadoDe("u");
  assert.equal(e.registro.rechazo.motivo, "Placa ilegible");
  assert.equal(e.tarjetas.moto.estado, "rechazada");
  assert.equal((await perfilDe("u")).solicitudConductor, false);
  assert.deepEqual(conPrefijo("tarjetas/u/t1/"), []);

  // Un rechazo de las fotos deja la tarjeta del registro como estaba.
  await sembrarRegistroConTarjeta();
  await llamar(identidadDecidir, "adm", { conductorId: "u", envioId: "e1", decision: "rechazar", tipo: "fotos", motivo: "Borrosa" });
  const f = await estadoDe("u");
  assert.equal(f.tarjetas.moto.estado, "en_revision");
  assert.equal(f.tarjetas.moto.conRegistro, true);
});

test("004: registroDecidir, con la tarjeta vista la aprueba; sin ella queda suelta; rechazar la rechaza (D-19, RF-16)", async () => {
  const sembrar = async () => {
    await db.doc("usuarios/adm").set({ rol: "admin" });
    await db.doc("usuarios/u").set({ rol: "conductor", solicitudConductor: true, placa: "ABC12D", tipoVehiculo: "moto" });
    await db.doc("conductores_estado/u").set({
      identidad: "validada", registro: { pendiente: true, origen: "app", tarjeta: "moto" }, tarjetas: { moto: enRevision("t1", { conRegistro: true }) },
    });
    conFotos("t1");
  };
  await sembrar();
  await llamar(registroDecidir, "adm", { uid: "u", decision: "aprobar", tarjetaVista: "t1" });
  let e = await estadoDe("u");
  assert.ok(e.activadoEn);
  assert.equal(e.tarjetas.moto.estado, "aprobada");
  assert.equal(e.tarjetaEnUso, true);

  await sembrar();
  await llamar(registroDecidir, "adm", { uid: "u", decision: "aprobar", tarjetaVista: "otro" });
  e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.conRegistro, false);
  assert.equal(e.tarjetas.moto.estado, "en_revision");

  await sembrar();
  await llamar(registroDecidir, "adm", { uid: "u", decision: "rechazar", motivo: "Tarjeta de otra placa" });
  e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.estado, "rechazada");
  assert.deepEqual(conPrefijo("tarjetas/u/t1/"), []);
});

test("004: registro aprobado con la tarjeta pendiente o la exigencia sin ella → aviso 'Falta la tarjeta'; con ella aprobada, el de hoy", async () => {
  const FALTA = "Falta que un administrador revise tu tarjeta de propiedad.";
  const sembrar = async (exigir) => {
    await db.doc("config/comision").set({ exigirTarjeta: exigir });
    await db.doc("usuarios/adm").set({ rol: "admin" });
    await db.doc("usuarios/u").set({ rol: "conductor", solicitudConductor: true, placa: "ABC12D", tipoVehiculo: "moto", fcmToken: "tok-u" });
    await db.doc("conductores_estado/u").set({
      identidad: "validada", registro: { pendiente: true, origen: "app", tarjeta: "moto" }, tarjetas: { moto: enRevision("t1", { conRegistro: true }) },
    });
    pushes.length = 0;
  };
  await sembrar(true);
  await llamar(registroDecidir, "adm", { uid: "u", decision: "aprobar" });
  assert.deepEqual(pushA("tok-u"), [FALTA]);
  assert.equal(pushes[0].data.title, "Registro de conductor aprobado");

  await sembrar(true);
  await llamar(registroDecidir, "adm", { uid: "u", decision: "aprobar", tarjetaVista: "t1" });
  assert.equal(pushA("tok-u").length, 1);
  assert.notEqual(pushA("tok-u")[0], FALTA);

  // Sin la exigencia, la tarjeta que no quedó aprobada (panel 1.0.13) también falta.
  await sembrar(false);
  await llamar(registroDecidir, "adm", { uid: "u", decision: "aprobar" });
  assert.deepEqual(pushA("tok-u"), [FALTA]);
  await sembrar(false);
  await llamar(registroDecidir, "adm", { uid: "u", decision: "aprobar", tarjetaVista: "t1" });
  assert.equal(pushA("tok-u").length, 1);
  assert.notEqual(pushA("tok-u")[0], FALTA);

  // Con las fotos (panel 1.0.13, sin tarjetaVista): el mismo texto.
  await sembrarRegistroConTarjeta();
  await db.doc("usuarios/u").set({ fcmToken: "tok-u" }, { merge: true });
  await db.doc("config/comision").set({ exigirTarjeta: true });
  pushes.length = 0;
  await llamar(identidadDecidir, "adm", { conductorId: "u", envioId: "e1", decision: "aprobar" });
  assert.deepEqual(pushA("tok-u"), [FALTA]);
  await sembrarRegistroConTarjeta();
  await db.doc("usuarios/u").set({ fcmToken: "tok-u" }, { merge: true });
  pushes.length = 0;
  await llamar(identidadDecidir, "adm", { conductorId: "u", envioId: "e1", decision: "aprobar", tarjetaVista: "t1" });
  assert.equal(pushA("tok-u").length, 1);
  assert.notEqual(pushA("tok-u")[0], FALTA);
});

test("004: disparador, la placa cambiada por otro camino pierde la tarjeta y se borran sus fotos (D-31)", async () => {
  const antes = { rol: "conductor", tipoVehiculo: "moto", placa: "ABC12D", vehiculos: { moto: { placa: "ABC12D", foto: "f" } } };
  await db.doc("conductores_estado/u").set({ identidad: "validada", activadoEn: haceUnaHora(), tarjetaEnUso: true, tarjetas: { moto: aprobadaMoto("t0") } });
  conFotos("t0");
  // El color no la pierde.
  await escribir("u", antes, { ...antes, colorVehiculo: "Otro" });
  assert.equal((await estadoDe("u")).tarjetaEnUso, true);

  await escribir("u", antes, { ...antes, placa: "XYZ99Z", vehiculos: { moto: { placa: "XYZ99Z", foto: "f" } } });
  const e = await estadoDe("u");
  assert.equal(e.tarjetas.moto, null);
  assert.equal(e.tarjetaEnUso, false);
  assert.deepEqual(conPrefijo("tarjetas/u/t0/"), []);
});

test("004: disparador, volver a la placa aprobada recalcula la marca (D-18)", async () => {
  const perfil = { rol: "conductor", tipoVehiculo: "moto", placa: "ABC12D" };
  await db.doc("conductores_estado/u").set({ identidad: "validada", activadoEn: haceUnaHora(), tarjetaEnUso: false, tarjetas: { moto: aprobadaMoto("t0") } });
  await escribir("u", { ...perfil, tipoVehiculo: "carro" }, perfil);
  assert.equal((await estadoDe("u")).tarjetaEnUso, true);
});

test("004: quitarConductor deja la cuenta sin tarjetas ni su carpeta (D-32, CA-24)", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("usuarios/u").set({ rol: "conductor", solicitudConductor: true, placa: "ABC12D" });
  await db.doc("conductores_estado/u").set({
    identidad: "validada", activadoEn: haceUnaHora(), tarjetaEnUso: true, tarjetaSueltaDesde: haceUnaHora(),
    tarjetas: { moto: aprobadaMoto("t0"), carro: enRevision("c1") },
  });
  conFotos("t0");
  conFotos("c1");
  subir("tarjetas/otro/x/frente.jpg");
  await llamar(quitarConductor, "adm", { uid: "u" });
  const e = await estadoDe("u");
  assert.equal(e.tarjetas, null);
  assert.equal(e.tarjetaEnUso, false);
  assert.equal(e.tarjetaSueltaDesde, undefined);
  assert.deepEqual(conPrefijo("tarjetas/u/"), []);
  assert.equal(conPrefijo("tarjetas/otro/").length, 1);
});

test("004: aceptar con la exigencia, sin la marca o con la placa distinta → tarjeta; con ella acepta (D-21)", async () => {
  await sembrar("con");
  await db.doc("config/comision").set({ exigirTarjeta: true }, { merge: true });
  await db.doc("usuarios/con").set({ tipoVehiculo: "moto", placa: "ABC12D" }, { merge: true });
  await solicitud("a");
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 }), (e) => e.details.motivo === "tarjeta");
  await assert.rejects(contraofertar(db, "con", { solicitudId: "a", valor: 7000 }), (e) => e.details.motivo === "tarjeta");

  await db.doc("conductores_estado/con").set({ tarjetaEnUso: true, tarjetas: { moto: aprobadaMoto("t0") } }, { merge: true });
  await db.doc("usuarios/con").set({ placa: "XYZ99Z" }, { merge: true });
  await assert.rejects(aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 }), (e) => e.details.motivo === "tarjeta");
  assert.equal((await db.doc("solicitudes/a").get()).data().estado, "buscando");

  // Contraoferta hecha con la tarjeta; el cliente la acepta cuando ya no cumple → no_disponible.
  await db.doc("usuarios/con").set({ placa: "ABC12D" }, { merge: true });
  await contraofertar(db, "con", { solicitudId: "a", valor: 7000 });
  await db.doc("usuarios/con").set({ placa: "XYZ99Z" }, { merge: true });
  await assert.rejects(aceptarOferta(db, "cli", { solicitudId: "a", conductorId: "con" }), (e) => e.details.motivo === "no_disponible");

  await db.doc("usuarios/con").set({ placa: "ABC12D" }, { merge: true });
  await aceptar(db, "con", { solicitudId: "a", valorVisto: 12000 });
  assert.equal((await db.doc("solicitudes/a").get()).data().estado, "asignado");
});

test("004: cambiarExigenciaTarjeta, con quién y cuándo; con la entrada en vigor quita la presencia de quien no cumple (D-20)", async () => {
  await sembrarRoles();
  await db.doc("config/comision").set({ pruebas: {} });
  assert.deepEqual(await llamar(cambiarExigenciaTarjeta, "adm", { encender: true }), { exigirTarjeta: true, presenciasBorradas: 0 });
  let c = (await db.doc("config/comision").get()).data();
  assert.equal(c.exigirTarjeta, true);
  assert.equal(c.exigirTarjetaPor, "adm");
  assert.ok(c.exigirTarjetaEn instanceof Timestamp);
  assert.deepEqual(c.pruebas, {}, "merge: lo demás sigue");
  await assert.rejects(llamar(cambiarExigenciaTarjeta, "adm", { encender: 1 }), (e) => e.code === "invalid-argument");

  await llamar(cambiarExigenciaTarjeta, "adm", { encender: false });
  await db.doc("config/comision").set({ entradaEnVigor: haceUnaHora() }, { merge: true });
  const conectado = async (uid, estado) => {
    await db.doc(`conductores_estado/${uid}`).set({ identidad: "validada", activadoEn: haceUnaHora(), ...estado });
    await db.doc(`conductores_conectados/${uid}`).set({ ubicacion: { lat: 8, lng: -73 } });
  };
  await conectado("sin", {});
  await conectado("conTarjeta", { tarjetaEnUso: true });
  const r = await llamar(cambiarExigenciaTarjeta, "adm", { encender: true });
  assert.deepEqual(r, { exigirTarjeta: true, presenciasBorradas: 1 });
  assert.equal((await db.doc("conductores_conectados/sin").get()).exists, false);
  assert.equal((await db.doc("conductores_conectados/conTarjeta").get()).exists, true);
  c = (await db.doc("config/comision").get()).data();
  assert.ok(c.entradaEnVigor, "no toca la entrada en vigor");
});

test("004: onConfigComisionEscrita no escribe nada al cambiar exigirTarjeta (D-20, CA-35)", async () => {
  const antes = { pruebas: { a: haceUnaHora() } };
  const despues = { ...antes, exigirTarjeta: true, exigirTarjetaPor: "adm", exigirTarjetaEn: Timestamp.now() };
  await onConfigComisionEscrita.run({ data: { before: doc(antes), after: doc(despues) } });
  assert.equal((await db.collection("conductores_estado").get()).size, 0);
});

test("004: el barrido de tareasCada30Min borra solo las fotos de tarjetas sin registrar de más de 1 h (D-25, CA-34)", async () => {
  const viejo = Date.now() - 2 * 60 * 60 * 1000;
  subir("tarjetas/u/t1/frente.jpg", { creado: viejo });
  subir("tarjetas/u/t2/frente.jpg", { creado: viejo, meta: { registrado: "2026-12-23T00:00:00Z" } });
  subir("tarjetas/u/t3/frente.jpg");
  subir("validaciones/u/e1/1.jpg", { creado: viejo });
  await tareasCada30Min.run({});
  assert.deepEqual([...archivos.keys()].sort(), ["tarjetas/u/t2/frente.jpg", "tarjetas/u/t3/frente.jpg", "validaciones/u/e1/1.jpg"]);
});

test("004: onCuentaEliminada borra las tarjetas de la cuenta (D-26)", async () => {
  conFotos("t0");
  subir("tarjetas/otro/x/frente.jpg");
  await onCuentaEliminada.run({ uid: "u" }, {});
  assert.deepEqual(conPrefijo("tarjetas/u/"), []);
  assert.equal(conPrefijo("tarjetas/otro/").length, 1);
});

test("004: volvió a modo cliente antes de la decisión: aprobar activa y aprueba la tarjeta; rechazar conserva la otra (respuesta 32)", async () => {
  await sembrarRegistroConTarjeta();
  await db.doc("usuarios/u").update({ rol: "cliente", fcmToken: "tok-u" });
  pushes.length = 0;
  const r = await llamar(identidadDecidir, "adm", { conductorId: "u", envioId: "e1", decision: "aprobar", tarjetaVista: "t1" });
  assert.deepEqual([r.rol, r.activado], ["cliente", true]);
  let e = await estadoDe("u");
  assert.ok(e.activadoEn);
  assert.equal(e.identidad, "validada");
  assert.equal(e.tarjetas.moto.estado, "aprobada");
  assert.deepEqual(pushA("tok-u"), ["Ya puedes pedir viajes y también conducir en Ride."]);

  // Ya validado: rechazar el registro en modo cliente no borra la tarjeta aprobada del carro.
  const antes = { rol: "cliente", solicitudConductor: true, placa: "ABC12D", tipoVehiculo: "moto" };
  await db.doc("usuarios/u").set(antes);
  await db.doc("conductores_estado/u").set({
    identidad: "validada", registro: { pendiente: true, origen: "app", tarjeta: "moto" },
    tarjetas: { carro: { ...aprobadaMoto("t9"), placa: "CAR123" }, moto: enRevision("t1", { conRegistro: true }) },
  });
  await llamar(registroDecidir, "adm", { uid: "u", decision: "rechazar", motivo: "Placa ilegible" });
  await escribir("u", antes, await perfilDe("u"));
  e = await estadoDe("u");
  assert.equal(e.tarjetas.carro.estado, "aprobada");
  assert.equal(e.tarjetas.moto.estado, "rechazada");
  assert.equal(e.activacionQuitada, undefined);
});

test("004: aprobar la identidad deja el registro pendiente; rechazarlo borra solo lo que falla (respuestas 33 y 34)", async () => {
  const url = "https://firebasestorage.googleapis.com/v0/b/x/o/usuarios%2Fu%2Fvehiculo.jpg?alt=media";
  const sembrarCon = async () => {
    await sembrarRegistroConTarjeta();
    subir("usuarios/u/vehiculo.jpg");
    await db.doc("usuarios/u").update({
      fcmToken: "tok-u", fotoVehiculo: url, modeloVehiculo: "Pulsar", colorVehiculo: "Negro",
      vehiculos: { moto: { placa: "ABC12D", foto: url, modelo: "Pulsar", color: "Negro" }, carro: { placa: "CAR123", foto: "otra", modelo: "Spark", color: "Rojo" } },
    });
    pushes.length = 0;
  };
  const rechazar = async (parte) => {
    const r = await llamar(identidadDecidir, "adm", { conductorId: "u", envioId: "e1", decision: "aprobar", separado: true });
    assert.deepEqual([r.identidad, r.activado, r.registroPendiente], ["validada", false, true]);
    const e = await estadoDe("u");
    assert.equal(e.registro.pendiente, true);
    assert.equal(e.tarjetas.moto.conRegistro, true);
    await llamar(registroDecidir, "adm", { uid: "u", decision: "rechazar", parte, motivo: "No coincide" });
  };

  await sembrarCon();
  await rechazar("vehiculo");
  let e = await estadoDe("u");
  let p = await perfilDe("u");
  assert.equal(e.identidad, "validada");
  assert.equal(e.activadoEn, undefined);
  assert.equal(e.registro.rechazo.motivo, "No coincide");
  // La tarjeta sirve: queda suelta, con sus fotos, para reutilizarla.
  assert.equal(e.tarjetas.moto.estado, "en_revision");
  assert.equal(e.tarjetas.moto.conRegistro, false);
  assert.equal(conPrefijo("tarjetas/u/t1/").length, 2);
  assert.deepEqual([p.solicitudConductor, p.placa, p.fotoVehiculo, p.modeloVehiculo, p.colorVehiculo], [false, "ABC12D", "", "", ""]);
  assert.deepEqual(p.vehiculos.moto, { placa: "ABC12D", foto: "", modelo: "", color: "" });
  assert.equal(p.vehiculos.carro.modelo, "Spark");
  assert.deepEqual(conPrefijo("usuarios/u/vehiculo"), []);
  assert.deepEqual(pushA("tok-u"), ["Ya puedes pedir viajes. Tu registro de conductor sigue en revisión.", "No coincide"]);

  await sembrarCon();
  await rechazar("tarjeta");
  e = await estadoDe("u");
  p = await perfilDe("u");
  assert.equal(e.identidad, "validada");
  assert.equal(e.tarjetas.moto.estado, "rechazada");
  assert.deepEqual(conPrefijo("tarjetas/u/t1/"), []);
  assert.deepEqual([p.fotoVehiculo, p.modeloVehiculo], [url, "Pulsar"]);
  assert.equal(conPrefijo("usuarios/u/vehiculo").length, 1);

  // Los dos aprobados, cada uno con su decisión.
  await sembrarCon();
  await llamar(identidadDecidir, "adm", { conductorId: "u", envioId: "e1", decision: "aprobar", separado: true });
  await llamar(registroDecidir, "adm", { uid: "u", decision: "aprobar", tarjetaVista: "t1" });
  e = await estadoDe("u");
  assert.ok(e.activadoEn);
  assert.equal(e.tarjetas.moto.estado, "aprobada");
});

test("004: rechazar la tarjeta del segundo vehículo por el vehículo borra solo su foto y modelo", async () => {
  const url = "https://firebasestorage.googleapis.com/v0/b/x/o/usuarios%2Fu%2Fcarro.jpg?alt=media";
  await db.doc("usuarios/adm").set({ rol: "admin" });
  const moto = { placa: "ABC12D", foto: "f", modelo: "Pulsar", color: "Negro" };
  await db.doc("usuarios/u").set({
    rol: "conductor", tipoVehiculo: "moto", placa: "ABC12D", fotoVehiculo: "f", modeloVehiculo: "Pulsar",
    vehiculos: { moto, carro: { placa: "CAR123", foto: url, modelo: "Spark", color: "Rojo" } },
  });
  subir("usuarios/u/carro.jpg");
  await db.doc("conductores_estado/u").set({
    identidad: "validada", activadoEn: haceUnaHora(), tarjetaEnUso: true, tarjetaSueltaDesde: haceUnaHora(),
    tarjetas: { moto: { ...enRevision("t1"), estado: "aprobada" }, carro: { ...enRevision("c1"), placa: "CAR123" } },
  });
  await llamar(tarjetaDecidir, "adm", { uid: "u", tipo: "carro", envioId: "c1", decision: "rechazar", parte: "vehiculo", motivo: "No es ese carro" });
  const e = await estadoDe("u");
  const p = await perfilDe("u");
  assert.equal(e.tarjetas.carro.estado, "rechazada");
  assert.equal(e.tarjetas.moto.estado, "aprobada");
  assert.equal(e.tarjetaEnUso, true);
  assert.deepEqual(p.vehiculos.carro, { placa: "CAR123", foto: "", modelo: "", color: "" });
  assert.deepEqual(p.vehiculos.moto, moto);
  assert.equal(p.modeloVehiculo, "Pulsar");
  assert.deepEqual(conPrefijo("usuarios/u/carro"), []);
  // Sin foto ni modelo nuevos no se puede enviar otra tarjeta.
  await assert.rejects(llamar(tarjetaEnviar, "u", { envioId: "c2", tipo: "carro" }), (err) => err.details?.motivo === "vehiculo_incompleto");
});

test("004: cambiar la foto de un vehículo aprobado lo devuelve a revisión, avisa y conserva las fotos de la tarjeta", async () => {
  await sembrarAdministradores();
  const moto = { placa: "ABC12D", foto: "f", modelo: "Pulsar", color: "Negro" };
  const antes = { rol: "conductor", nombre: "Alirio", tipoVehiculo: "moto", placa: "ABC12D", fotoVehiculo: "f", modeloVehiculo: "Pulsar", vehiculos: { moto } };
  await db.doc("conductores_estado/u").set({
    identidad: "validada", activadoEn: haceUnaHora(), tarjetaEnUso: true,
    tarjetas: { moto: { ...enRevision("t1"), estado: "aprobada", vehiculo: { foto: "f", modelo: "pulsar" } } },
  });
  fotosTarjeta("u", "t1");
  pushes.length = 0;
  await escribir("u", antes, { ...antes, fotoVehiculo: "f2", vehiculos: { moto: { ...moto, foto: "f2" } } });
  const e = await estadoDe("u");
  assert.equal(e.tarjetas.moto.estado, "en_revision");
  assert.equal(e.tarjetas.moto.vehiculo.foto, "f2");
  assert.equal(e.tarjetaEnUso, false);
  assert.ok(e.tarjetaSueltaDesde instanceof Timestamp);
  assert.ok(e.activadoEn);
  assert.equal(conPrefijo("tarjetas/u/t1/").length, 2);
  assert.deepEqual(pushA("tok-adm"), ["Alirio cambió la foto o el modelo de su vehículo."]);
});

test("004: la revisión que mostró otra foto no decide; con la de ahora, sí", async () => {
  await db.doc("usuarios/adm").set({ rol: "admin" });
  await db.doc("usuarios/u").set({ rol: "conductor", tipoVehiculo: "moto", placa: "ABC12D", fotoVehiculo: "f2", modeloVehiculo: "Pulsar" });
  await db.doc("conductores_estado/u").set({ identidad: "validada", activadoEn: haceUnaHora(), tarjetas: { moto: enRevision("t1") } });
  fotosTarjeta("u", "t1");
  const datos = { uid: "u", tipo: "moto", envioId: "t1", decision: "aprobar" };
  await assert.rejects(llamar(tarjetaDecidir, "adm", { ...datos, vehiculoVisto: { foto: "f1", modelo: "Pulsar" } }), (e) => e.details.motivo === "vehiculo_cambiado");
  assert.equal((await estadoDe("u")).tarjetas.moto.estado, "en_revision");
  await llamar(tarjetaDecidir, "adm", { ...datos, vehiculoVisto: { foto: "f2", modelo: "Pulsar" } });
  const e = await estadoDe("u");
  assert.deepEqual([e.tarjetas.moto.estado, e.tarjetaEnUso], ["aprobada", true]);
});

test("004: el barrido no borra las fotos sin marca de una tarjeta guardada", async () => {
  const viejo = Date.now() - 2 * 60 * 60 * 1000;
  await db.doc("conductores_estado/u").set({ tarjetas: { moto: enRevision("t1") } });
  for (const t of ["t1", "t2"]) subir(`tarjetas/u/${t}/frente.jpg`, { creado: viejo });
  await tareasCada30Min.run({});
  assert.deepEqual(conPrefijo("tarjetas/"), ["tarjetas/u/t1/frente.jpg"]);
});

test("004: disparador en desorden: la marca sale del perfil de ahora, no del evento viejo", async () => {
  const moto = { rol: "conductor", tipoVehiculo: "moto", placa: "ABC12D", vehiculos: { moto: { placa: "ABC12D", foto: "f" }, carro: { placa: "CAR123", foto: "f" } } };
  const carro = { ...moto, tipoVehiculo: "carro", placa: "CAR123" };
  await db.doc("conductores_estado/u").set({ identidad: "validada", activadoEn: haceUnaHora(), tarjetaEnUso: true, tarjetas: { moto: aprobadaMoto("t0") } });
  await db.doc("usuarios/u").set(moto);
  await onUsuarioConductorCambiado.run({ params: { uid: "u" }, data: { before: doc(moto), after: doc(carro) } });
  const e = await estadoDe("u");
  assert.equal(e.tarjetaEnUso, true);
  assert.equal(e.tarjetas.moto.estado, "aprobada");
});

test("004: un registro de la 1.0.13 encima deja suelta la tarjeta del anterior", async () => {
  await db.doc("conductores_estado/u").set({ identidad: "validada", registro: { pendiente: true, origen: "app", tarjeta: "moto", enviadoEn: haceUnaHora() }, tarjetas: { moto: enRevision("t1", { conRegistro: true }) } });
  await escribir("u", { rol: "cliente" }, { rol: "conductor", solicitudConductor: true, solicitudConductorAt: Timestamp.now(), placa: "ABC12D" });
  const e = await estadoDe("u");
  assert.equal(e.registro.tarjeta, null);
  assert.equal(e.tarjetas.moto.conRegistro, false);
  assert.ok(e.tarjetaSueltaDesde instanceof Timestamp);
});

// ── Avisos a los administradores ─────────────────────────────────────────

/** Dos administradores: uno con todos los avisos y otro solo con las que nadie acepta. */
const sembrarAdministradores = () => Promise.all([
  db.doc("usuarios/adm").set({ rol: "admin", fcmToken: "tok-adm" }),
  db.doc("usuarios/adm2").set({ rol: "administrador", fcmToken: "tok-adm2", avisarSolicitudes: false }),
]);
const tiposA = (token) => pushes.filter((m) => m.token === token).map((m) => m.data.type);

test("solicitud nueva: avisa una vez a los administradores que no lo apagaron", async () => {
  await sembrarAdministradores();
  await solicitud("s1", { cliente: { id: "cli", nombre: "Laura" }, tipoVehiculo: "moto" });
  const event = { id: "ev1", params: { solicitudId: "s1" }, data: await db.doc("solicitudes/s1").get() };
  await onNuevaSolicitudCreada.run(event);
  await onNuevaSolicitudCreada.run(event);
  assert.deepEqual(tiposA("tok-adm"), ["solicitud_admin"]);
  assert.deepEqual(pushA("tok-adm"), ["Laura pide moto."]);
  assert.deepEqual(tiposA("tok-adm2"), []);
});

test("nadie la acepta en 3 min: una vez a todos; a los 15 min se cancela igual que antes", async () => {
  await sembrarAdministradores();
  const hace = (min) => Timestamp.fromMillis(Date.now() - min * 60 * 1000);
  await Promise.all([
    solicitud("s1", { createdAt: hace(1) }),
    solicitud("s2", { createdAt: hace(4), cliente: { id: "c", nombre: "Diana" } }),
    solicitud("s3", { createdAt: hace(16) }),
  ]);
  await cancelarSolicitudesBuscandoInactivas.run({});
  await cancelarSolicitudesBuscandoInactivas.run({});
  for (const token of ["tok-adm", "tok-adm2"]) {
    assert.deepEqual(tiposA(token), ["solicitud_sin_aceptar"]);
    assert.deepEqual(pushA(token), ["Diana busca hace 4 min."]);
  }
  const estados = await Promise.all(["s1", "s2", "s3"].map(async (id) => (await db.doc(`solicitudes/${id}`).get()).get("estado")));
  assert.deepEqual(estados, ["buscando", "buscando", "cancelado"]);
});

test("aceptada mientras se cancelaban las vencidas: el viaje sigue", async () => {
  await solicitud("s1", { createdAt: Timestamp.fromMillis(Date.now() - 16 * 60 * 1000) });
  // La consulta ya la leyó en "buscando"; la aceptan antes de escribir.
  const original = Firestore.prototype.runTransaction;
  Firestore.prototype.runTransaction = async function (...args) {
    Firestore.prototype.runTransaction = original;
    await db.doc("solicitudes/s1").update({ estado: "asignado" });
    return original.apply(this, args);
  };
  try {
    await cancelarSolicitudesBuscandoInactivas.run({});
  } finally {
    Firestore.prototype.runTransaction = original;
  }
  assert.equal((await db.doc("solicitudes/s1").get()).get("estado"), "asignado");
});

test("una tarjeta suelta avisa a los administradores; con el registro no, ya avisa el registro (004 RF-18)", async () => {
  await sembrarAdministradores();
  await db.doc("usuarios/u").set({ rol: "conductor", nombre: "Alirio", tipoVehiculo: "moto", placa: "ABC12D", vehiculos: { moto: { placa: "ABC12D", foto: "f", modelo: "Pulsar" } } });
  await db.doc("conductores_estado/u").set({ identidad: "validada", activadoEn: haceUnaHora() });
  subir("tarjetas/u/t1/frente.jpg");
  subir("tarjetas/u/t1/reverso.jpg");
  await llamar(tarjetaEnviar, "u", { envioId: "t1", tipo: "moto" });
  assert.deepEqual(pushA("tok-adm"), ["Alirio envió la tarjeta de su vehículo."]);
});

test("enviarMensaje: solo un administrador, a los elegidos que reciben avisos", async () => {
  await sembrarRoles();
  await db.doc("usuarios/a").set({ rol: "cliente", fcmToken: "t-a" });
  await db.doc("usuarios/b").set({ rol: "conductor", fcmToken: "t-b" });
  await db.doc("usuarios/apagado").set({ rol: "cliente", fcmToken: "t-apagado", promos: false });
  await db.doc("usuarios/otro").set({ rol: "cliente", fcmToken: "t-otro" });
  const datos = { titulo: "¿Fiesta?", cuerpo: "Vuelve con Ride.", audiencia: "usuarios", uids: ["a", "b", "apagado", "noexiste", "a"] };
  pushes.length = 0;
  for (const uid of [null, "cli", "con", "falso"]) await assert.rejects(llamar(enviarMensaje, uid, datos));
  for (const malo of [{ uids: [] }, { uids: ["a/b"] }, { uids: [1] }, { audiencia: "toString" }, { cuerpo: " " }]) {
    await assert.rejects(llamar(enviarMensaje, "adm", { ...datos, ...malo }), { code: "invalid-argument" });
  }
  assert.equal(pushes.length, 0);

  assert.deepEqual(await llamar(enviarMensaje, "adm", datos), { ok: true, enviados: 2 });
  assert.deepEqual(pushes.map((m) => m.token).sort(), ["t-a", "t-b"]);
  assert.deepEqual([pushes[0].data.type, pushes[0].notification.title], ["promo", "¿Fiesta?"]);

  pushes.length = 0;
  assert.deepEqual(await llamar(enviarMensaje, "adm", { ...datos, audiencia: "clientes" }), { ok: true, enviados: null });
  assert.equal(pushes[0].condition, "'promos_clientes' in topics");
});

test("recordatorios: perfil, 'Ser conductor' y fotos a medias, una vez por espera", async () => {
  const { enviarRecordatorios } = require("./recordatorios");
  const hace2h = Timestamp.fromMillis(Date.now() - 2 * 60 * 60 * 1000);
  await db.doc("usuarios/perfil").set({ rol: "cliente", isProfileComplete: false, createdAt: hace2h, fcmToken: "t-perfil" });
  await db.doc("usuarios/completo").set({ rol: "cliente", isProfileComplete: true, createdAt: hace2h, fcmToken: "t-completo" });
  await db.doc("usuarios/reciente").set({ rol: "cliente", isProfileComplete: false, createdAt: Timestamp.now(), fcmToken: "t-reciente" });
  await db.doc("usuarios/form").set({ rol: "cliente", isProfileComplete: true, registroConductorIniciadoAt: hace2h, fcmToken: "t-form" });
  await db.doc("usuarios/envio").set({ rol: "conductor", isProfileComplete: true, solicitudConductor: true, registroConductorIniciadoAt: hace2h, fcmToken: "t-envio" });
  await db.doc("conductores_estado/envio").set(require("./registro_conductor").cambiosPorEnvio(null, hace2h, "app", "moto"));
  const enviados = [];
  const enviar = async (m) => enviados.push(...m);

  assert.equal(await enviarRecordatorios(db, enviar), 3);
  assert.deepEqual(enviados.map((m) => [m.token, m.data.type]).sort(),
    [["t-envio", "completar_fotos"], ["t-form", "completar_conductor"], ["t-perfil", "completar_perfil"]]);
  assert.equal((await db.doc("usuarios/perfil").get()).get("recordatorios.perfil.n"), 1);
  assert.equal((await db.doc("usuarios/envio").get()).get("registroConductorIniciadoAt"), undefined);

  // Enseguida no se repite; al día siguiente, el segundo.
  assert.equal(await enviarRecordatorios(db, enviar), 0);
  assert.equal(await enviarRecordatorios(db, enviar, Date.now() + 24 * 60 * 60 * 1000), 4);
});

test("onSolicitudActualizada: cada cambio llega a sus tareas, y repetido no avisa ni cuenta dos veces", async () => {
  const llegar = (antes, despues, id) => onSolicitudActualizada.run({
    id,
    time: new Date().toISOString(),
    params: { solicitudId: "s1" },
    data: { before: { data: () => antes }, after: { data: () => despues } },
  });
  await db.doc("usuarios/cli").set({ fcmToken: "tCli" });
  await db.doc("usuarios/con").set({ fcmToken: "tCon", nombre: "Ana" });
  const viaje = (estado, extra = {}) => ({
    estado,
    metodoPago: "Efectivo",
    createdAt: Timestamp.now(),
    cliente: { id: "cli", ubicacion: { lat: 8, lng: -73 } },
    conductor: { id: "con", nombre: "Ana", lat: 9, lng: -73 },
    ...extra,
  });
  await db.doc("solicitudes/s1").set(viaje("en ruta"));

  // Medio de pago: al conductor.
  await llegar(viaje("en ruta"), viaje("en ruta", { metodoPago: "Nequi" }), "e1");
  assert.equal(pushA("tCon").length, 1);
  assert.equal(pushA("tCli").length, 0);

  // Completado: aviso al cliente y estadística del día, una vez aunque se repita.
  const completado = viaje("completado", { completedAt: Timestamp.now() });
  await llegar(viaje("en ruta"), completado, "e2");
  // Quitar la barra de la pantalla bloqueada sí se puede repetir: no se ve.
  const avisosCli = () => pushA("tCli").filter(Boolean).length;
  const avisos = avisosCli();
  assert.ok(avisos > 0);
  await llegar(viaje("en ruta"), completado, "e2");
  assert.equal(avisosCli(), avisos);

  // Calificación: al promedio del conductor, también una vez.
  for (let i = 0; i < 2; i++) await llegar(completado, { ...completado, calificacion: 4 }, "e3");
  const con = (await db.doc("usuarios/con").get()).data();
  assert.equal(con.calificacionPromedio, 4);
  assert.equal(con.totalCalificaciones, 1);
});

test("onPosicionConductor: avisa que está cerca una vez, solo mientras va a recogerlo", async () => {
  await db.doc("usuarios/cli").set({ fcmToken: "tCli" });
  const viaje = (estado) => ({
    estado,
    cliente: { id: "cli", ubicacion: { lat: 8, lng: -73 } },
    conductor: { id: "con", nombre: "Ana", lat: 9, lng: -73 },
  });
  const mover = (antes, despues) => onPosicionConductor.run({
    id: "p1",
    params: { solicitudId: "s1", documento: "posicion" },
    data: { before: { data: () => antes }, after: { data: () => despues } },
  });
  const tipos = () => pushes.filter((m) => m.token === "tCli").map((m) => m.data.type);
  const lejos = { lat: 8.5, lng: -73 }, cerca = { lat: 8.0005, lng: -73 };

  await db.doc("solicitudes/s1").set(viaje("en ruta"));
  await mover(lejos, cerca);
  assert.deepEqual(tipos(), []);

  await db.doc("solicitudes/s1").set(viaje("asignado"));
  await mover(undefined, lejos);
  assert.deepEqual(tipos(), ["llegada_en_vivo"]);
  await mover(lejos, cerca);
  await mover(cerca, { lat: 8.0001, lng: -73 });
  assert.equal(tipos().filter((t) => t === "conductor_cerca").length, 1);

  // En ruta: la barra hasta el destino, sin repetir "está cerca" ni pasar de una por minuto.
  pushes.length = 0;
  await db.doc("solicitudes/s1").set({ ...viaje("en ruta"), destino: { lat: 8.1, lng: -73, direccion: "Terminal" } });
  await mover(cerca, { lat: 8.05, lng: -73 });
  await mover({ lat: 8.05, lng: -73 }, { lat: 8.06, lng: -73 });
  assert.deepEqual(tipos(), ["llegada_en_vivo"]);
  assert.match(pushes[0].data.title, /^Llegas en \d+ min/);
  assert.equal(pushes[0].data.body, "Terminal");
  assert.equal(pushes[0].data.progreso, "50");

  // Una posición atendida cuando el viaje ya terminó no vuelve a poner la barra.
  await db.doc("llegadas_en_vivo/s1").delete();
  await db.doc("solicitudes/s1").update({ estado: "completado" });
  pushes.length = 0;
  const enRuta = (lat) => ({ ...viaje("en ruta"), destino: { lat: 8.1, lng: -73 }, conductor: { id: "con", lat, lng: -73 } });
  await onSolicitudActualizada.run({
    id: "tarde",
    params: { solicitudId: "s1" },
    data: { before: { data: () => enRuta(8.05) }, after: { data: () => enRuta(8.09) } },
  });
  assert.deepEqual(tipos(), []);
  assert.equal((await db.doc("llegadas_en_vivo/s1").get()).exists, false);

  // Al purgar la solicitud no queda nada, y el borrado no la dispara.
  await mover(cerca, undefined);
});

test("purgar una cancelada borra también la posición del conductor", async () => {
  await db.doc("solicitudes/s1").set({ estado: "cancelado", cancelledAt: Timestamp.fromMillis(Date.now() - 48 * 60 * 60 * 1000) });
  await db.doc("solicitudes/s1/vivo/posicion").set({ lat: 8, lng: -73 });
  await purgarSolicitudesCanceladas.run({});
  assert.equal((await db.doc("solicitudes/s1").get()).exists, false);
  assert.equal((await db.doc("solicitudes/s1/vivo/posicion").get()).exists, false);
});
