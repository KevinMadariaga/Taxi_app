const test = require("node:test");
const assert = require("node:assert/strict");

// Lo pide el disparador de Auth (`onCuentaEliminada`) al leer su definición.
process.env.GCLOUD_PROJECT ??= "demo-ride";
// Antes de cargar `index.js`, que toma `getFirestore` al cargarse: aquí nada
// puede tocar la base.
let accesos = 0;
Object.defineProperty(require("firebase-admin/firestore"), "getFirestore", {
  value: () => {
    accesos++;
    throw new Error("sin base en este test");
  },
});
const funciones = require("./index");
const { tareas, atenderCambio } = require("./cambios_solicitud");

const cambio = (antes, despues) => ({
  id: "e1",
  time: "2026-12-29T15:00:00Z",
  params: { solicitudId: "s1" },
  data: { before: { data: () => antes }, after: { data: () => despues } },
});

test("una tarea que falla no detiene a las demás y queda en el registro", async (t) => {
  const registro = t.mock.method(console, "error", () => {});
  const vistos = [];
  const evento = cambio({}, {});
  await atenderCambio(evento, [
    ["a", async (e) => vistos.push(["a", e])],
    ["falla", async () => { throw new Error("uy"); }],
    ["falla al empezar", () => { throw new Error("uy"); }],
    ["b", async (e) => vistos.push(["b", e])],
  ]);
  assert.deepEqual(vistos, [["a", evento], ["b", evento]]);
  assert.equal(registro.mock.callCount(), 2);
  for (const { arguments: [texto] } of registro.mock.calls) assert.match(texto, /falla.* \(solicitud s1\)/);
});

test("un solo disparador para los cambios de solicitudes, con las nueve tareas", () => {
  const disparadores = Object.entries(funciones).filter(([, f]) => {
    const e = f.__endpoint?.eventTrigger;
    return e?.eventType === "google.cloud.firestore.document.v1.updated" &&
      e.eventFilterPathPatterns?.document === "solicitudes/{solicitudId}";
  }).map(([nombre]) => nombre);
  assert.deepEqual(disparadores, ["onSolicitudActualizada"]);
  assert.deepEqual(tareas.map(([nombre]) => nombre).sort(), [
    "estadisticasSolicitudEstado",
    "onCalificacionRegistrada",
    "onConductorProximidadCliente",
    "onContraofertaCreada",
    "onLlegadaEnVivo",
    "onMetodoPagoCambiado",
    "onSolicitudDejaDeBuscar",
    "onSolicitudEstadoChange",
    "onSolicitudEstadoChangeConductor",
  ]);
});

test("a bordo y sin coordenadas del destino, una posición nueva no toca la base", async (t) => {
  const registro = t.mock.method(console, "error", () => {});
  const viaje = (lat) => ({
    estado: "en ruta",
    metodoPago: "Efectivo",
    cliente: { id: "cli", ubicacion: { lat: 8, lng: -73 } },
    conductor: { id: "con", lat, lng: -73 },
  });
  await funciones.onSolicitudActualizada.run(cambio(viaje(8.1), viaje(8.2)));
  assert.equal(accesos, 0);
  assert.equal(registro.mock.callCount(), 0);
});
