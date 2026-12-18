const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {
  PORCENTAJE,
  MOTIVOS_EXENTOS,
  rolPenalizado,
  calcularAjuste,
  procesarPenalizacion,
  seConservaCancelada,
} = require("./penalizaciones");

/** Lo justo de Firestore para las transacciones de este módulo. */
function fakeDb(docs) {
  const tx = {
    get: async (ruta) => ({ exists: ruta in docs, data: () => structuredClone(docs[ruta]) }),
    set: (ruta, data) => { docs[ruta] = structuredClone(data); },
    update: (ruta, cambios) => {
      for (const [clave, valor] of Object.entries(cambios)) {
        const partes = clave.split(".");
        const ultima = partes.pop();
        partes.reduce((o, p) => o[p], docs[ruta])[ultima] = valor;
      }
    },
  };
  return {
    collection: (c) => ({ doc: (id) => `${c}/${id}` }),
    runTransaction: (fn) => fn(tx),
  };
}

const viaje = (estado, total = 11000) => ({
  estado,
  cliente: { id: "u1" },
  conductor: { id: "c1" },
  tarifa: { total },
});

/** Cambia el estado del viaje y corre lo que haría el trigger. */
async function pasarA(docs, id, estadoNuevo, cambios = {}) {
  const doc = docs[`solicitudes/${id}`];
  const estadoAnterior = doc.estado;
  Object.assign(doc, cambios, { estado: estadoNuevo });
  await procesarPenalizacion(fakeDb(docs), {
    solicitudId: id,
    estadoAnterior,
    estadoNuevo,
    data: structuredClone(doc),
    normalizar: (e) => e,
    unaVez: async () => true,
    ahora: 1,
  });
}

const cancelar = (por, extra = {}) => ({
  cancelledBy: por,
  cancelReason: "Otro motivo",
  avisoPenalizacion: true,
  ...extra,
});

test("solo debe quien cancela en ruta, avisado y sin motivo exento", () => {
  const rol = (extra, antes = "en ruta") =>
    rolPenalizado(antes, "cancelado", { ...cancelar("cliente"), ...extra });
  assert.equal(rol({}), "cliente");
  assert.equal(rol({ cancelledBy: "conductor" }), "conductor");
  assert.equal(rol({}, "en camino"), null);
  assert.equal(rol({ avisoPenalizacion: undefined }), null, "app vieja");
  assert.equal(rol({ cancelledBy: undefined }), null, "lo canceló el servidor");
  assert.equal(rol({ cancelReason: "No me siento seguro" }), null);
  assert.equal(rol({ cancelReason: "El cliente pidió cancelar" }), "cliente");
  assert.equal(
    rol({ cancelledBy: "conductor", cancelReason: "El cliente pidió cancelar" }),
    null
  );
  assert.equal(rolPenalizado("en ruta", "completado", cancelar("cliente")), null);
});

test("la app avisa con las mismas reglas con las que se cobra", () => {
  const app = fs.readFileSync(
    path.join(__dirname, "../lib/domain/models/penalty.dart"),
    "utf8"
  );
  const motivos = (nombre) => {
    const lista = app.match(new RegExp(`${nombre} = \\{([^}]*)\\}`))[1];
    return [...lista.matchAll(/'([^']+)'/g)].map((m) => m[1]).sort();
  };
  assert.deepEqual(motivos("clientExemptReasons"), [...MOTIVOS_EXENTOS.cliente].sort());
  assert.deepEqual(motivos("driverExemptReasons"), [...MOTIVOS_EXENTOS.conductor].sort());
  assert.equal(Number(app.match(/penaltyPercent = (\d+)/)[1]), PORCENTAJE);
});

test("ajuste: 10 % redondeado a $100, uno solo por viaje", () => {
  assert.equal(calcularAjuste(11000, { cliente: true }).valor, 1100);
  assert.equal(calcularAjuste(11000, { conductor: true }).valor, -1100);
  assert.equal(calcularAjuste(8700, { cliente: true }).valor, 900);
  assert.equal(calcularAjuste(11000, { cliente: true, conductor: true }).rol, "cliente");
  assert.equal(calcularAjuste(11000, {}), null);
  for (const total of [0, undefined, NaN, "11000", 300]) {
    assert.equal(calcularAjuste(total, { cliente: true }), null);
  }
});

test("la primera cancelación en ruta solo avisa; la segunda se cobra", async () => {
  const docs = {
    "solicitudes/v1": viaje("en ruta"),
    "solicitudes/v2": viaje("en ruta"),
  };
  await pasarA(docs, "v1", "cancelado", cancelar("cliente"));
  assert.deepEqual(docs["penalizaciones/u1"], { avisos: { cliente: 1 } });
  assert.equal(docs["solicitudes/v1"].canceladaEnRuta, true);

  await pasarA(docs, "v2", "cancelado", cancelar("cliente"));
  assert.equal(docs["penalizaciones/u1"].cliente.solicitudId, "v2");
  // Cobrada la segunda, el conteo vuelve a empezar.
  assert.equal(docs["penalizaciones/u1"].avisos.cliente, 0);
});

test("con motivo exento no cuenta, pero queda marcada como cancelada en ruta", async () => {
  const docs = { "solicitudes/v1": viaje("en ruta") };
  await pasarA(
    docs,
    "v1",
    "cancelado",
    cancelar("cliente", { cancelReason: "No me siento seguro" })
  );
  assert.equal(docs["penalizaciones/u1"], undefined);
  assert.equal(docs["solicitudes/v1"].canceladaEnRuta, true);
});

test("si falla marcar el viaje, la cancelación ya quedó contada", async () => {
  const docs = { "solicitudes/v1": viaje("en ruta") };
  const db = fakeDb(docs);
  const real = db.runTransaction;
  db.runTransaction = async (fn) => {
    const tx = { get: async () => ({ exists: false }), update: () => {
      throw new Error("NOT_FOUND");
    } };
    // Solo la marca usa update; el resto va a la base de prueba.
    return fn.toString().includes("canceladaEnRuta") ? fn(tx) : real(fn);
  };
  Object.assign(docs["solicitudes/v1"], cancelar("cliente"), { estado: "cancelado" });
  await assert.rejects(
    procesarPenalizacion(db, {
      solicitudId: "v1",
      estadoAnterior: "en ruta",
      estadoNuevo: "cancelado",
      data: structuredClone(docs["solicitudes/v1"]),
      normalizar: (e) => e,
      unaVez: async () => true,
      ahora: 1,
    })
  );
  assert.deepEqual(docs["penalizaciones/u1"], { avisos: { cliente: 1 } });
});

test("la purga conserva solo las canceladas en ruta", () => {
  assert.equal(seConservaCancelada({ canceladaEnRuta: true }), true);
  assert.equal(seConservaCancelada({ estado: "cancelado" }), false);
});

test("cancelar antes de ir en ruta no marca ni cuenta", async () => {
  const docs = { "solicitudes/v1": viaje("en camino") };
  await pasarA(docs, "v1", "cancelado", cancelar("cliente"));
  assert.equal(docs["penalizaciones/u1"], undefined);
  assert.equal(docs["solicitudes/v1"].canceladaEnRuta, undefined);
});

test("el cliente cancela, paga de más en el siguiente y queda a paz", async () => {
  const docs = {
    // Ya había cancelado en ruta una vez: esta se cobra.
    "penalizaciones/u1": { avisos: { cliente: 1 } },
    "solicitudes/v1": viaje("en ruta"),
    "solicitudes/v2": viaje("buscando"),
    "solicitudes/v3": viaje("buscando"),
  };
  await pasarA(docs, "v1", "cancelado", cancelar("cliente"));
  assert.equal(docs["penalizaciones/u1"].cliente.solicitudId, "v1");

  await pasarA(docs, "v2", "asignado");
  assert.equal(docs["solicitudes/v2"].tarifa.total, 12100);
  assert.equal(docs["solicitudes/v2"].ajustePenalizacion.valorOriginal, 11000);
  // Evento repetido: no se cobra dos veces.
  await pasarA(docs, "v2", "asignado");
  assert.equal(docs["solicitudes/v2"].tarifa.total, 12100);
  // Otro viaje a la vez (uno programado): tampoco.
  await pasarA(docs, "v3", "asignado");
  assert.equal(docs["solicitudes/v3"].tarifa.total, 11000);

  await pasarA(docs, "v2", "completado");
  assert.deepEqual(docs["penalizaciones/u1"], { avisos: { cliente: 0 } });
});

test("si ese viaje se cancela, la deuda pasa al siguiente sin acumularse", async () => {
  const docs = {
    "penalizaciones/c1": { conductor: { solicitudId: "v0" }, cliente: { solicitudId: "x" } },
    "solicitudes/v1": viaje("buscando"),
    "solicitudes/v2": viaje("buscando"),
  };
  await pasarA(docs, "v1", "asignado");
  assert.equal(docs["solicitudes/v1"].tarifa.total, 9900);
  docs["solicitudes/v1"].estado = "en ruta";
  await pasarA(docs, "v1", "cancelado", cancelar("conductor"));
  assert.deepEqual(docs["penalizaciones/c1"].conductor, { solicitudId: "v0" });

  await pasarA(docs, "v2", "asignado");
  assert.equal(docs["solicitudes/v2"].tarifa.total, 9900);
  await pasarA(docs, "v2", "completado");
  // La que debe como cliente sigue ahí.
  assert.deepEqual(docs["penalizaciones/c1"], { cliente: { solicitudId: "x" } });
});

test("deben los dos: se cobra la del cliente y queda la del conductor", async () => {
  const docs = {
    "penalizaciones/u1": { cliente: { solicitudId: "a" } },
    "penalizaciones/c1": { conductor: { solicitudId: "b" } },
    "solicitudes/v1": viaje("buscando"),
  };
  await pasarA(docs, "v1", "asignado");
  assert.equal(docs["solicitudes/v1"].tarifa.total, 12100);
  await pasarA(docs, "v1", "completado");
  assert.deepEqual(docs["penalizaciones/u1"], {});
  assert.deepEqual(docs["penalizaciones/c1"].conductor, { solicitudId: "b" });
});

test("un viaje que ya se cerró no se ajusta", async () => {
  const docs = {
    "penalizaciones/u1": { cliente: { solicitudId: "a" } },
    "solicitudes/v1": viaje("completado"),
  };
  await procesarPenalizacion(fakeDb(docs), {
    solicitudId: "v1",
    estadoAnterior: "buscando",
    estadoNuevo: "asignado",
    data: viaje("asignado"),
    normalizar: (e) => e,
  });
  assert.equal(docs["solicitudes/v1"].tarifa.total, 11000);
});
