const test = require("node:test");
const assert = require("node:assert/strict");
const { tocaRevisar, toca, perfilAMedias, conductorAMedias, faltanFotos } = require("./recordatorios");
const { cambiosPorEnvio } = require("./registro_conductor");

const HORA = 60 * 60 * 1000;
const AHORA = Date.UTC(2026, 11, 26, 14, 10); // 9:10 en Colombia

test("se revisa de día, una vez por hora elegida", () => {
  assert.equal(tocaRevisar(AHORA), true);
  assert.equal(tocaRevisar(AHORA + HORA / 2), false);
  assert.equal(tocaRevisar(AHORA + HORA), false);
  assert.equal(tocaRevisar(Date.UTC(2026, 11, 26, 7, 0)), false);
});

test("el primero a la hora, luego al día siguiente y a los tres días; nunca un cuarto", () => {
  const hace = (h) => new Date(AHORA - h * HORA);
  assert.equal(toca(null, hace(0.5), AHORA), false);
  assert.equal(toca(null, hace(1), AHORA), true);
  assert.equal(toca(null, null, AHORA), true); // cuenta vieja sin fecha
  assert.equal(toca({ n: 1, en: hace(5) }, hace(900), AHORA), false);
  assert.equal(toca({ n: 1, en: hace(24) }, hace(900), AHORA), true);
  assert.equal(toca({ n: 2, en: hace(24) }, hace(900), AHORA), false);
  assert.equal(toca({ n: 2, en: hace(72) }, hace(900), AHORA), true);
  assert.equal(toca({ n: 3, en: hace(900) }, hace(900), AHORA), false);
});

test("a quién le falta qué", () => {
  const p = { fcmToken: "t", isProfileComplete: false };
  assert.equal(perfilAMedias(p), true);
  for (const otro of [{ isProfileComplete: true }, { fcmToken: null }, { deshabilitado: true }, { promos: false }, { rol: "admin" }, { rol: "conductor" }]) {
    assert.equal(perfilAMedias({ ...p, ...otro }), false, JSON.stringify(otro));
  }
  const c = { fcmToken: "t", rol: "cliente", registroConductorIniciadoAt: new Date(1) };
  assert.equal(conductorAMedias(c), true);
  for (const otro of [{ solicitudConductor: true }, { rol: "conductor" }, { registroConductorIniciadoAt: null }]) {
    assert.equal(conductorAMedias({ ...c, ...otro }), false, JSON.stringify(otro));
  }
  // Como lo deja el servidor al enviar "Ser conductor".
  const estado = cambiosPorEnvio({ identidad: "sin_validar" }, new Date(1), "app", "moto");
  assert.equal(faltanFotos(estado), true);
  assert.equal(faltanFotos({ ...estado, identidad: "sin_validar" }), true);
  for (const otro of [{ identidad: "en_revision" }, { identidad: "validada" }, { activadoEn: new Date(1) }, { registro: { ...estado.registro, rechazo: {} } }, { registro: undefined }]) {
    assert.equal(faltanFotos({ ...estado, ...otro }), false, JSON.stringify(otro));
  }
});
