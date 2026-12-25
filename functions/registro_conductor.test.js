// Correr: cd functions && node --test

const test = require("node:test");
const assert = require("node:assert/strict");

const {
  rolCuenta,
  tienePlaca,
  registroEnviado,
  esEnvioDeRegistro,
  cambiosPorEnvio,
  esQuitarDePanelAnterior,
  quitarActivacion,
  decidirRegistro,
} = require("./registro_conductor");
const { avisoActivacionConductor } = require("./membresias");

const AHORA = 1000;
const ts = (ms) => ({ toMillis: () => ms });
const codigo = (c) => (e) => e.codigo === c;
const VALIDADA = { identidad: "validada" };

test("rol de la cuenta: rol, role y, en cuentas viejas, tipoUsuario", () => {
  assert.equal(rolCuenta({ rol: " Conductor " }), "conductor");
  assert.equal(rolCuenta({ role: "cliente" }), "cliente");
  assert.equal(rolCuenta({ tipoUsuario: "conductor" }), "conductor");
  assert.equal(rolCuenta({ rol: "cliente", tipoUsuario: "conductor" }), "cliente");
  assert.equal(rolCuenta({}), null);
  assert.equal(rolCuenta(null), null);
});

test("placa en la raíz o en algún vehículo", () => {
  assert.equal(tienePlaca({ placa: "ABC123" }), true);
  assert.equal(tienePlaca({ vehiculos: { moto: { placa: "XYZ12A" } } }), true);
  assert.equal(tienePlaca({ placa: " ", vehiculos: { carro: { placa: "" }, moto: null } }), false);
  assert.equal(tienePlaca(null), false);
});

test("registro enviado = 'Pidió ser conductor' en true y placa", () => {
  assert.equal(registroEnviado({ solicitudConductor: true, placa: "ABC123" }), true);
  assert.equal(registroEnviado({ solicitudConductor: true }), false);
  assert.equal(registroEnviado({ solicitudConductor: false, placa: "ABC123" }), false);
});

test("envío de registro: false → true, y también con la marca ya en true y fecha nueva (RF-33, CA-28)", () => {
  assert.equal(esEnvioDeRegistro(null, { solicitudConductor: true }), true);
  assert.equal(esEnvioDeRegistro({ solicitudConductor: false }, { solicitudConductor: true, solicitudConductorAt: ts(5) }), true);
  assert.equal(
    esEnvioDeRegistro({ solicitudConductor: true, solicitudConductorAt: ts(1) }, { solicitudConductor: true, solicitudConductorAt: ts(5) }),
    true,
  );
  // Otra escritura del perfil (token, conectado) no es un envío.
  assert.equal(
    esEnvioDeRegistro({ solicitudConductor: true, solicitudConductorAt: ts(5) }, { solicitudConductor: true, solicitudConductorAt: ts(5) }),
    false,
  );
  assert.equal(esEnvioDeRegistro({ solicitudConductor: true }, { solicitudConductor: false }), false);
  assert.equal(esEnvioDeRegistro({ solicitudConductor: true }, null), false);
});

test("con la marca ya en true y fecha nueva también avisa a los administradores (RF-33, CA-28)", () => {
  const modo = { config: {}, uid: "c1", ahora: AHORA };
  const aviso = avisoActivacionConductor(
    { solicitudConductor: true, solicitudConductorAt: ts(1) },
    { solicitudConductor: true, solicitudConductorAt: ts(5), nombre: "Ana" },
    modo,
  );
  assert.equal(aviso.title, "Nuevo conductor por validar");
  assert.equal(
    avisoActivacionConductor({ solicitudConductor: true, solicitudConductorAt: ts(5) }, { solicitudConductor: true, solicitudConductorAt: ts(5) }, modo),
    null,
  );
});

test("envío con la identidad validada y sin activación → pendiente (D-6, RF-32)", () => {
  assert.deepEqual(cambiosPorEnvio(VALIDADA, AHORA), {
    registro: {
      enviadoEn: AHORA, conIdentidad: true, pendiente: true, rechazo: null, decididoPor: null, decididoEn: null,
      origen: "perfil", tarjeta: null,
    },
  });
});

test("envío escrito en el perfil (1.0.13): origen 'perfil', sin tarjeta; el de la función, 'app' con su tarjeta (D-24)", () => {
  assert.deepEqual(
    [cambiosPorEnvio(VALIDADA, AHORA, "perfil").registro.origen, cambiosPorEnvio(VALIDADA, AHORA, "perfil").registro.tarjeta],
    ["perfil", null],
  );
  const app = cambiosPorEnvio(VALIDADA, AHORA, "app", "moto").registro;
  assert.deepEqual([app.origen, app.tarjeta], ["app", "moto"]);
});

test("envío sin identidad validada: se decide con las fotos, no entra en la lista sin fotos", () => {
  for (const estado of [null, { identidad: "sin_validar" }, { identidad: "en_revision" }, { identidad: "rechazada" }]) {
    const { registro } = cambiosPorEnvio(estado, AHORA);
    assert.equal(registro.pendiente, false, JSON.stringify(estado));
    assert.equal(registro.conIdentidad, false);
    assert.equal(registro.enviadoEn, AHORA);
  }
});

test("reenvío tras un rechazo: vuelve a pendiente y se borra el rechazo (CA-28)", () => {
  const rechazado = { ...VALIDADA, registro: { pendiente: false, rechazo: { motivo: "Placa", por: "a", en: 1 } } };
  const { registro } = cambiosPorEnvio(rechazado, AHORA);
  assert.equal(registro.pendiente, true);
  assert.equal(registro.rechazo, null);
});

test("envío de quien ya está activado no queda pendiente", () => {
  assert.equal(cambiosPorEnvio({ ...VALIDADA, activadoEn: 7 }, AHORA).registro.pendiente, false);
});

// --- "Quitar conductor" del panel 1.0.13 (D-11, RF-35, CA-29) ---

const PANEL = { rol: "cliente", tipoUsuario: "cliente", solicitudConductor: false, membresia: "", servicioActivo: false };
const ACTIVADO = { ...VALIDADA, activadoEn: 7 };
const quitaPanel = (antes, despues, estado = ACTIVADO) =>
  esQuitarDePanelAnterior(antes, despues) ? quitarActivacion(estado, { origen: "panel_anterior", por: null }, AHORA) : null;

test("panel anterior: con tipoUsuario antes en conductor o sin valor, quita la activación (CA-29)", () => {
  for (const antes of [
    { rol: "conductor", tipoUsuario: "conductor", solicitudConductor: true },
    { rol: "conductor", solicitudConductor: true },
    { rol: "conductor", solicitudConductor: false },
  ]) {
    assert.deepEqual(quitaPanel(antes, { ...antes, ...PANEL }), {
      activadoEn: null,
      registro: { pendiente: false },
      activacionQuitada: { origen: "panel_anterior", por: null, en: AHORA },
      tarjetas: null,
      tarjetaEnUso: false,
    }, JSON.stringify(antes));
  }
});

test("panel anterior: con tipoUsuario ya en cliente y solicitudConductor en true, también (CA-29)", () => {
  const antes = { rol: "conductor", tipoUsuario: "cliente", solicitudConductor: true };
  assert.equal(esQuitarDePanelAnterior(antes, { ...antes, ...PANEL }), true);
  assert.ok(quitaPanel(antes, { ...antes, ...PANEL }));
});

test("panel anterior: quita también solo el registro pendiente", () => {
  const antes = { rol: "conductor", solicitudConductor: true };
  const c = quitaPanel(antes, { ...antes, ...PANEL }, { ...VALIDADA, registro: { pendiente: true } });
  assert.deepEqual(c.registro, { pendiente: false });
});

test("no es el panel anterior: cambiar a modo cliente, 'Ser conductor', pasar a modo conductor (CA-29)", () => {
  // Cambiar a modo cliente solo escribe el rol, también con tipoUsuario cliente heredado.
  for (const antes of [
    { rol: "conductor", tipoUsuario: "conductor", solicitudConductor: true },
    { rol: "conductor", tipoUsuario: "cliente", solicitudConductor: true },
    { rol: "conductor", tipoUsuario: "cliente", solicitudConductor: false },
  ]) {
    assert.equal(esQuitarDePanelAnterior(antes, { ...antes, rol: "cliente" }), false, JSON.stringify(antes));
  }
  const cliente = { rol: "cliente", tipoUsuario: "cliente", solicitudConductor: false };
  assert.equal(esQuitarDePanelAnterior(cliente, { ...cliente, rol: "conductor", solicitudConductor: true, placa: "A" }), false);
  assert.equal(esQuitarDePanelAnterior(cliente, { ...cliente, rol: "conductor", tipoUsuario: "conductor" }), false);
  // Perfil nuevo: no hay un "antes" que quitar.
  assert.equal(esQuitarDePanelAnterior(null, PANEL), false);
  assert.equal(esQuitarDePanelAnterior({ rol: "conductor" }, null), false);
});

test("las escrituras del servidor no quitan nada otra vez: rechazo del registro y 'Quitar conductor' de la 004 (CA-29)", () => {
  // Rechazo de un registro con la cuenta en modo cliente: solicitudConductor true → false.
  const antes = { rol: "cliente", tipoUsuario: "cliente", solicitudConductor: true, placa: "A" };
  const despues = { ...antes, solicitudConductor: false };
  const trasRechazo = { ...VALIDADA, registro: { pendiente: false, rechazo: { motivo: "m", por: "a", en: 1 } } };
  assert.equal(quitaPanel(antes, despues, trasRechazo), null);
  // "Quitar conductor" de la 004: en la misma operación ya quitó activación y pendiente.
  const conductor = { rol: "conductor", tipoUsuario: "conductor", solicitudConductor: true, placa: "A" };
  const yaQuitado = { ...VALIDADA, activadoEn: null, registro: { pendiente: false }, activacionQuitada: { origen: "quitar_conductor" } };
  assert.equal(quitaPanel(conductor, { ...conductor, ...PANEL }, yaQuitado), null);
});

test("riesgo aceptado: con solicitudConductor ya en false y tipoUsuario ya en cliente no se detecta (RF-35, R-7)", () => {
  const antes = { rol: "conductor", tipoUsuario: "cliente", solicitudConductor: false };
  assert.equal(esQuitarDePanelAnterior(antes, { ...antes, ...PANEL }), false);
});

test("quitarActivacion: null sin nada que quitar; nunca toca identidad, intentos ni foto aprobada", () => {
  assert.equal(quitarActivacion(null, { origen: "quitar_conductor", por: "a" }, AHORA), null);
  assert.equal(quitarActivacion(VALIDADA, { origen: "quitar_conductor", por: "a" }, AHORA), null);
  assert.equal(quitarActivacion({ ...VALIDADA, registro: { pendiente: false } }, { origen: "quitar_conductor", por: "a" }, AHORA), null);
  const c = quitarActivacion({ ...ACTIVADO, intentosUsados: 1, fotoAprobadaUrl: "u", saldo: 5000 }, { origen: "quitar_conductor", por: "a" }, AHORA);
  assert.deepEqual(Object.keys(c).sort(), ["activacionQuitada", "activadoEn", "registro", "tarjetaEnUso", "tarjetas"]);
  assert.deepEqual(c.activacionQuitada, { origen: "quitar_conductor", por: "a", en: AHORA });
});

test("quitarActivacion también quita las tarjetas, aprobadas y en revisión, aunque no haya activación (D-32, RF-35)", () => {
  const datos = { origen: "quitar_conductor", por: "a", borrar: "<borrar>" };
  const soloTarjetas = { ...VALIDADA, tarjetas: { moto: { estado: "en_revision" } }, tarjetaSueltaDesde: 5 };
  assert.deepEqual(quitarActivacion(soloTarjetas, datos, AHORA), {
    activadoEn: null,
    registro: { pendiente: false },
    activacionQuitada: { origen: "quitar_conductor", por: "a", en: AHORA },
    tarjetas: null,
    tarjetaEnUso: false,
    tarjetaSueltaDesde: "<borrar>",
  });
  assert.ok(quitarActivacion({ ...VALIDADA, tarjetaEnUso: true }, datos, AHORA));
  // Tarjetas ya quitadas (null o vacías): nada que escribir.
  assert.equal(quitarActivacion({ ...VALIDADA, tarjetas: null, tarjetaEnUso: false }, datos, AHORA), null);
  assert.equal(quitarActivacion({ ...VALIDADA, tarjetas: { carro: null } }, datos, AHORA), null);
});

// --- Registro sin fotos (RF-33, D-9, CA-28) ---

const PENDIENTE = { ...VALIDADA, intentosUsados: 1, registro: { enviadoEn: 5, conIdentidad: true, pendiente: true, rechazo: null } };

test("aprobar el registro activa, sin tocar identidad ni intentos; no cambia solicitudConductor (RF-33)", () => {
  const r = decidirRegistro(PENDIENTE, { decision: "aprobar", por: "admin1" }, AHORA);
  assert.deepEqual(r.cambios, {
    activadoEn: AHORA,
    registro: { pendiente: false, rechazo: null, decididoPor: "admin1", decididoEn: AHORA },
  });
  assert.deepEqual(r.decision, { envioId: null, decision: "aprobar", tipo: "registro", motivo: null, por: "admin1", en: AHORA });
  assert.equal(r.perfil, null);
});

test("rechazar el registro: motivo, quién y cuándo, solicitudConductor en false, sin gastar intento (CA-28)", () => {
  const r = decidirRegistro(PENDIENTE, { decision: "rechazar", motivo: " La placa no coincide ", por: "admin1" }, AHORA);
  const rechazo = { motivo: "La placa no coincide", por: "admin1", en: AHORA };
  assert.deepEqual(r.cambios, { registro: { pendiente: false, rechazo, decididoPor: "admin1", decididoEn: AHORA } });
  assert.deepEqual(r.perfil, { solicitudConductor: false });
  assert.deepEqual(r.decision, { envioId: null, decision: "rechazar", tipo: "registro", motivo: "La placa no coincide", por: "admin1", en: AHORA });
  assert.equal(r.cambios.intentosUsados, undefined);
});

test("rechazar sin motivo o decisión desconocida → error", () => {
  assert.throws(() => decidirRegistro(PENDIENTE, { decision: "rechazar", motivo: " ", por: "a" }, AHORA), codigo("argumento"));
  assert.throws(() => decidirRegistro(PENDIENTE, { decision: "otra", por: "a" }, AHORA), codigo("argumento"));
});

test("vale la primera decisión; sin identidad validada o sin pendiente → ya resuelto (RF-33)", () => {
  const ap = { decision: "aprobar", por: "a" };
  const tras = { ...PENDIENTE, ...decidirRegistro(PENDIENTE, ap, AHORA).cambios };
  assert.throws(() => decidirRegistro(tras, ap, AHORA), codigo("ya_resuelto"));
  assert.throws(() => decidirRegistro({ ...PENDIENTE, identidad: "sin_validar" }, ap, AHORA), codigo("ya_resuelto"));
  assert.throws(() => decidirRegistro({ ...VALIDADA, registro: { pendiente: false } }, ap, AHORA), codigo("ya_resuelto"));
  assert.throws(() => decidirRegistro(null, ap, AHORA), codigo("ya_resuelto"));
});

test("rechazo del servidor en modo cliente con tarjetas: no es el panel y no las quita (CA-29)", () => {
  const antes = { rol: "cliente", tipoUsuario: "conductor", solicitudConductor: true, placa: "A", updatedAt: 5 };
  const estado = { ...VALIDADA, registro: { pendiente: false }, tarjetas: { carro: { estado: "aprobada" }, moto: { estado: "rechazada" } } };
  assert.equal(quitaPanel(antes, { ...antes, solicitudConductor: false }, estado), null);
  // El panel anterior sobre una cuenta en modo cliente sí se detecta: escribe `updatedAt`.
  assert.ok(quitaPanel(antes, { ...antes, solicitudConductor: false, updatedAt: 6 }, estado));
  assert.ok(quitaPanel(antes, { ...antes, ...PANEL, updatedAt: 6 }, estado));
});

test("quitarActivacion borra la fecha del registro enviado sin validar, una sola vez", () => {
  const estado = { identidad: "sin_validar", registro: { pendiente: false, enviadoEn: 5 } };
  const c = quitarActivacion(estado, { origen: "quitar_conductor", por: "a" }, AHORA);
  assert.deepEqual(c.registro, { pendiente: false, enviadoEn: null });
  assert.equal(quitarActivacion({ ...estado, registro: c.registro }, { origen: "quitar_conductor", por: "a" }, AHORA), null);
});
