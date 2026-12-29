const test = require("node:test");
const assert = require("node:assert/strict");
const {
  INTERVALO_MS,
  etapa,
  debeActualizar,
  formatoDistancia,
  contenido,
  mensaje,
  mensajeIos,
  APP_GROUP_ID,
} = require("./llegada_en_vivo");

const conductor = { nombre: "Carlos", placa: "ABC123", modelo: "Spark", color: "gris" };

test("la etapa sale del estado del viaje", () => {
  assert.equal(etapa("asignado"), "llegando");
  assert.equal(etapa("en espera"), "llego");
  assert.equal(etapa("en camino"), "llego");
  assert.equal(etapa("en ruta"), "viajando");
  for (const e of ["cancelado", "sin respuesta", "completado"]) {
    assert.equal(etapa(e), "fin");
  }
});

test("se envía cada 30 s o cada 100 m, lo que pase primero", () => {
  const previo = { at: 0, lat: 0, lng: 0 };
  assert.equal(debeActualizar(null, 0, null), true);
  assert.equal(debeActualizar(previo, INTERVALO_MS - 1, 20), false);
  assert.equal(debeActualizar(previo, INTERVALO_MS, 0), true);
  assert.equal(debeActualizar(previo, 5000, 100), true);
});

test("la distancia se escribe igual que en la app", () => {
  assert.equal(formatoDistancia(850.4), "850 m");
  assert.equal(formatoDistancia(1200), "1.20 km");
});

test("llegando: minutos, distancia, conductor y avance", () => {
  const c = contenido({ etapa: "llegando", distancia: 1200, distanciaInicial: 3000, conductor });
  assert.equal(c.title, "Llega en 3 min · 1.20 km");
  assert.equal(c.body, "Carlos · Spark gris · ABC123");
  assert.equal(c.progreso, 60);
});

test("si se aleja, la barra no pasa de cero ni de cien", () => {
  const c = contenido({ etapa: "llegando", distancia: 4000, distanciaInicial: 3000, conductor: {} });
  assert.equal(c.progreso, 0);
  assert.equal(c.body, "Tu conductor");
});

test("llegó: placa y código, barra llena", () => {
  const c = contenido({ etapa: "llego", conductor, codigo: "4821" });
  assert.deepEqual(c, { title: "Tu conductor llegó", body: "Te espera · ABC123 · Código 4821", progreso: 100 });
  assert.equal(contenido({ etapa: "llego", conductor }).body, "Te espera · ABC123");
});

test("en ruta: cuánto falta para el destino, una por minuto y sin llenarse", () => {
  const p = { etapa: "viajando", distanciaInicial: 5000, conductor, destino: "Terminal" };
  const c = contenido({ ...p, distancia: 2000 });
  assert.deepEqual(c, { title: "Llegas en 5 min · 2.00 km", body: "Terminal · ABC123", progreso: 60 });
  assert.equal(contenido({ ...p, distancia: 0 }).progreso, 99);
  const previo = { at: 0, lat: 0, lng: 0 };
  assert.equal(debeActualizar(previo, 30000, 900, "viajando"), false);
  assert.equal(debeActualizar(previo, 58000, 0, "viajando"), true);
});

test("fin: no hay contenido y el push pide quitarla", () => {
  assert.equal(contenido({ etapa: "fin" }), null);
  const m = mensaje("tok", "s1", null);
  assert.equal(m.data.fin, "1");
  assert.equal(m.data.title, undefined);
});

test("el push es solo de datos, en texto, y para Android", () => {
  const m = mensaje("tok", "s1", { title: "t", body: "b", progreso: 60 });
  assert.equal(m.token, "tok");
  assert.deepEqual(m.data, { type: "llegada_en_vivo", solicitudId: "s1", fin: "0", title: "t", body: "b", progreso: "60" });
  assert.equal(m.notification, undefined);
  assert.equal(m.apns, undefined);
  assert.equal(m.android.priority, "high");
});

test("iPhone: actualiza la Live Activity con su token y el estado del widget", () => {
  const m = mensajeIos("fcm", "la", { title: "t", body: "b", progreso: 60 }, 1_700_000_000_500);
  assert.equal(m.token, "fcm");
  assert.equal(m.apns.live_activity_token, "la");
  assert.equal(m.apns.headers["apns-priority"], "5");
  assert.deepEqual(m.apns.payload.aps, {
    timestamp: 1_700_000_000,
    event: "update",
    "content-state": { appGroupId: APP_GROUP_ID, title: "t", body: "b", progress: 0.6 },
  });
  assert.equal(m.data, undefined);
});

test("iPhone: llegó va con prioridad alta y el fin la termina ya", () => {
  const llego = mensajeIos("fcm", "la", { title: "t", body: "b", progreso: 100 }, 0);
  assert.equal(llego.apns.headers["apns-priority"], "10");
  const fin = mensajeIos("fcm", "la", null, 5000);
  assert.equal(fin.apns.payload.aps.event, "end");
  assert.equal(fin.apns.payload.aps["dismissal-date"], 5);
  assert.equal(fin.apns.headers["apns-priority"], "10");
});
