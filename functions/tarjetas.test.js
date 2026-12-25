// Correr: cd functions && node --test

const test = require("node:test");
const assert = require("node:assert/strict");

const {
  normalizarPlaca,
  placaDe,
  tarjetaEnUso,
  sueltaDesde,
  rutasTarjeta,
  carpetaTarjetas,
  envioTarjeta,
  decidirTarjeta,
  porDecisionDeRegistro,
  perdidasPorPerfil,
  soltarDelRegistro,
  huerfanas,
  faltaTarjeta,
  aviso,
} = require("./tarjetas");

const AHORA = 1000;
const BORRAR = "<borrar>";
const HORA = 60 * 60 * 1000;
const codigo = (c) => (e) => e.codigo === c;

const fotos = (envioId) => ({ frente: `tarjetas/u1/${envioId}/frente.jpg`, reverso: `tarjetas/u1/${envioId}/reverso.jpg` });
const aprobada = (placa = "ABC12D", envioId = "t0") => ({
  estado: "aprobada", envioId, placa, ...fotos(envioId), enviadoEn: 1, conRegistro: false,
  rechazo: null, decididoPor: "a", decididoEn: 2,
});
const enRevision = (extra = {}, envioId = "t1") => ({
  estado: "en_revision", envioId, placa: "ABC12D", ...fotos(envioId), enviadoEn: 500, conRegistro: false,
  rechazo: null, decididoPor: null, decididoEn: null, ...extra,
});
const MOTO = { foto: "https://v/moto", placa: "ABC 12D", modelo: "Pulsar", color: "Negro" };
const PERFIL = { rol: "conductor", tipoVehiculo: "moto", placa: "ABC 12D", vehiculos: { moto: MOTO } };

// --- Marca "tarjeta del vehículo en uso" (D-18) ---

test("placa normalizada: mayúsculas y sin espacios", () => {
  assert.equal(normalizarPlaca(" abc 12d "), "ABC12D");
  assert.equal(normalizarPlaca("  "), null);
  assert.equal(normalizarPlaca(null), null);
  assert.equal(normalizarPlaca(123), null);
});

test("placa de un vehículo: la de `vehiculos.{tipo}`; un perfil sin `vehiculos` cuenta con la raíz", () => {
  assert.equal(placaDe(PERFIL, "moto"), "ABC12D");
  assert.equal(placaDe(PERFIL, "carro"), null);
  assert.equal(placaDe({ placa: "xyz 1" }, "carro"), "XYZ1");
  assert.equal(placaDe({ placa: "xyz 1", tipoVehiculo: "moto" }, "carro"), null);
  assert.equal(placaDe({ placa: "xyz 1", tipoVehiculo: "Moto" }, "moto"), "XYZ1");
  assert.equal(placaDe(null, "moto"), null);
});

test("tarjetaEnUso: aprobada, con la placa de la raíz normalizada y del tipo en uso", () => {
  assert.equal(tarjetaEnUso(PERFIL, { moto: aprobada() }), true);
  assert.equal(tarjetaEnUso({ ...PERFIL, placa: " abc12d", tipoVehiculo: "MOTO" }, { moto: aprobada() }), true);
  // La placa de la raíz es la que cuenta, no la de `vehiculos`.
  assert.equal(tarjetaEnUso({ ...PERFIL, placa: "ZZZ999" }, { moto: aprobada() }), false);
  // Otro tipo aprobado con la misma placa: no.
  assert.equal(tarjetaEnUso(PERFIL, { carro: aprobada() }), false);
  // Perfil viejo sin tipo: solo la placa.
  assert.equal(tarjetaEnUso({ placa: "ABC12D" }, { carro: aprobada() }), true);
  // En revisión o rechazada no dan la marca.
  assert.equal(tarjetaEnUso(PERFIL, { moto: enRevision() }), false);
  assert.equal(tarjetaEnUso(PERFIL, { moto: { ...aprobada(), estado: "rechazada" } }), false);
  for (const [perfil, tarjetas] of [[null, { moto: aprobada() }], [PERFIL, null], [PERFIL, {}], [{ tipoVehiculo: "moto" }, { moto: aprobada() }]]) {
    assert.equal(tarjetaEnUso(perfil, tarjetas), false);
  }
});

test("sueltaDesde: la tarjeta suelta en revisión más antigua; sin ninguna, null", () => {
  assert.equal(sueltaDesde({ carro: enRevision({ enviadoEn: 700 }), moto: enRevision({ enviadoEn: 500 }) }), 500);
  // La de un registro y las ya decididas no cuentan.
  assert.equal(sueltaDesde({ carro: enRevision({ conRegistro: true }), moto: aprobada() }), null);
  assert.equal(sueltaDesde(null), null);
  // Una recién escrita (la hora del servidor aún no es un número) va después de las que ya tienen hora.
  const ahora = { servidor: true };
  assert.equal(sueltaDesde({ carro: enRevision({ enviadoEn: ahora }), moto: enRevision({ enviadoEn: 500 }) }), 500);
  assert.equal(sueltaDesde({ carro: enRevision({ enviadoEn: ahora }) }), ahora);
});

test("rutas de las fotos: `tarjetas/{uid}/{envioId}/`, sin salir de su carpeta", () => {
  assert.deepEqual(rutasTarjeta("u1", "t1"), { carpeta: "tarjetas/u1/t1/", ...fotos("t1") });
  assert.equal(carpetaTarjetas("u1"), "tarjetas/u1/");
  assert.throws(() => rutasTarjeta("u1", "../t1"), codigo("argumento"));
  assert.throws(() => carpetaTarjetas(""), codigo("argumento"));
});

// --- Envío (D-23) ---

const REVISADO = { foto: "https://v/moto", modelo: "pulsar" };
const VEHICULO = { placa: " abc 12d ", modelo: " Pulsar ", color: "Negro ", foto: "https://v/moto" };
const CAMPOS_VEHICULO = {
  vehiculos: { moto: { foto: "https://v/moto", placa: "ABC 12D", modelo: "Pulsar", color: "Negro" } },
};
const CAMPOS_EN_USO = {
  tipoVehiculo: "moto", fotoVehiculo: "https://v/moto", placa: "ABC 12D", modeloVehiculo: "Pulsar", colorVehiculo: "Negro",
};
const enviarCon = (estado, perfil, datos) => envioTarjeta(estado, perfil, { uid: "u1", envioId: "t1", tipo: "moto", borrar: BORRAR, ...datos }, AHORA);

test("envío de 'Ser conductor': los campos de `_vehicleFields` en uso + rol, solicitudConductor y servicioActivo, y el registro con su tarjeta", () => {
  const r = enviarCon({ identidad: "validada" }, { rol: "cliente" }, { registro: true, vehiculo: VEHICULO });
  assert.deepEqual(r.perfil, {
    ...CAMPOS_VEHICULO, ...CAMPOS_EN_USO,
    rol: "conductor", solicitudConductor: true, solicitudConductorAt: AHORA, servicioActivo: false, updatedAt: AHORA,
  });
  assert.deepEqual(r.estado.registro, {
    enviadoEn: AHORA, conIdentidad: true, pendiente: true, rechazo: null, decididoPor: null, decididoEn: null,
    origen: "app", tarjeta: "moto",
  });
  assert.deepEqual(r.estado.tarjetas, {
    moto: {
      estado: "en_revision", envioId: "t1", placa: "ABC12D", ...fotos("t1"), enviadoEn: AHORA, conRegistro: true, vehiculo: REVISADO, cambioVehiculo: false,
      rechazo: null, decididoPor: null, decididoEn: null,
    },
  });
  assert.equal(r.estado.tarjetaEnUso, false);
  // La tarjeta del registro no es suelta: va dentro de su revisión.
  assert.equal("tarjetaSueltaDesde" in r.estado, false);
  assert.deepEqual(r.borrar, []);
});

test("envío de 'Ser conductor' sin identidad validada: se decide con las fotos", () => {
  const r = enviarCon({ identidad: "en_revision" }, { rol: "conductor" }, { registro: true, vehiculo: VEHICULO });
  assert.equal(r.estado.registro.pendiente, false);
  assert.equal(r.estado.registro.conIdentidad, false);
  assert.equal(enviarCon(null, { rol: "cliente" }, { registro: true, vehiculo: VEHICULO }).estado.registro.pendiente, false);
});

test("vehículo nuevo o placa cambiada en 'Mis vehículos': los campos de hoy de saveVehicle, tarjeta suelta", () => {
  const otro = enviarCon({ identidad: "validada" }, { rol: "conductor", tipoVehiculo: "carro", placa: "CAR123" }, { vehiculo: VEHICULO, enUso: false });
  assert.deepEqual(otro.perfil, { ...CAMPOS_VEHICULO, updatedAt: AHORA });
  assert.equal(otro.estado.tarjetas.moto.conRegistro, false);
  assert.equal(otro.estado.tarjetaSueltaDesde, AHORA);
  assert.equal("registro" in otro.estado, false);
  const enUso = enviarCon({ identidad: "validada" }, PERFIL, { vehiculo: VEHICULO, enUso: true });
  assert.deepEqual(enUso.perfil, { ...CAMPOS_VEHICULO, ...CAMPOS_EN_USO, updatedAt: AHORA });
});

test("tarjeta suelta de un conductor actual: la placa del perfil, sin escribir el perfil (RF-41)", () => {
  const r = enviarCon({ identidad: "validada", activadoEn: 7 }, PERFIL, {});
  assert.equal(r.perfil, null);
  assert.equal(r.estado.tarjetas.moto.placa, "ABC12D");
  assert.equal(r.estado.tarjetaSueltaDesde, AHORA);
  // Perfil viejo, solo con la raíz.
  assert.equal(enviarCon({}, { rol: "conductor", placa: "old 1", fotoVehiculo: "f", modeloVehiculo: "Boxer" }, {}).estado.tarjetas.moto.placa, "OLD1");
  assert.throws(() => enviarCon({}, { rol: "conductor", tipoVehiculo: "carro", placa: "CAR1" }, {}), codigo("sin_vehiculo"));
});

test("otra tarjeta en revisión para ese vehículo → tarjeta_en_revision; el mismo envío repetido no hace nada", () => {
  const estado = { tarjetas: { moto: enRevision({}, "t0") } };
  assert.throws(() => enviarCon(estado, PERFIL, {}), codigo("tarjeta_en_revision"));
  assert.throws(() => enviarCon(estado, PERFIL, { vehiculo: VEHICULO }), codigo("tarjeta_en_revision"));
  // La de otro registro en revisión sí impide "Ser conductor".
  const delRegistro = { tarjetas: { moto: enRevision({ conRegistro: true }, "t0") } };
  assert.throws(() => enviarCon(delRegistro, PERFIL, { registro: true, vehiculo: VEHICULO }), codigo("tarjeta_en_revision"));
  assert.equal(enviarCon({ tarjetas: { moto: enRevision() } }, PERFIL, {}), null);
  assert.equal(enviarCon({ tarjetas: { moto: enRevision({ conRegistro: true }) } }, PERFIL, { registro: true, vehiculo: VEHICULO }), null);
  // La del otro vehículo no impide.
  assert.ok(enviarCon({ tarjetas: { carro: enRevision({ placa: "CAR1" }, "t0") } }, PERFIL, {}));
});

test("cada vehículo con su foto, su modelo y su propia tarjeta", () => {
  // Sin foto o sin modelo no hay con qué comparar la tarjeta.
  for (const falta of ["foto", "modelo"]) {
    assert.throws(() => enviarCon({}, { ...PERFIL, vehiculos: { moto: { ...MOTO, [falta]: "" } } }, {}), codigo("vehiculo_incompleto"), falta);
  }
  // El modelo del vehículo en uso puede estar solo en la raíz.
  assert.ok(enviarCon({}, { ...PERFIL, modeloVehiculo: "Pulsar", vehiculos: { moto: { ...MOTO, modelo: "" } } }, {}));
  // La misma placa no vale para los dos; una rechazada no cuenta.
  for (const carro of [aprobada(), enRevision()]) {
    assert.throws(() => enviarCon({ tarjetas: { carro } }, PERFIL, { envioId: "n1" }), codigo("placa_repetida"));
    assert.throws(() => enviarCon({ tarjetas: { carro } }, PERFIL, { envioId: "n1", vehiculo: VEHICULO }), codigo("placa_repetida"));
  }
  assert.ok(enviarCon({ tarjetas: { carro: { ...aprobada(), estado: "rechazada" } } }, PERFIL, { envioId: "n1" }));
  // "Ser conductor" ya activado tampoco; sin activar corrige el tipo y la del otro se descarta.
  for (const carro of [aprobada("ABC12D", "c0"), enRevision({}, "c0"), enRevision({ conRegistro: true }, "c0")]) {
    const datos = { registro: true, vehiculo: VEHICULO, envioId: "n1" };
    assert.throws(() => enviarCon({ activadoEn: 1, tarjetas: { carro } }, PERFIL, datos), codigo("placa_repetida"));
    const r = enviarCon({ tarjetas: { carro } }, PERFIL, datos);
    assert.deepEqual([r.estado.tarjetas.carro, r.estado.tarjetas.moto.estado, r.borrar], [null, "en_revision", ["tarjetas/u1/c0/"]]);
  }
  // Aprobar la de la moto no aprueba la del carro.
  const conCarro = { ...PERFIL, tipoVehiculo: "carro", placa: "CAR1", vehiculos: { moto: MOTO, carro: { placa: "CAR1", foto: "f", modelo: "Spark" } } };
  assert.equal(tarjetaEnUso(conCarro, { moto: aprobada() }), false);
  assert.equal(tarjetaEnUso(conCarro, { moto: aprobada(), carro: aprobada("CAR1") }), true);
});

test("reintento fuera del registro con el envío de la tarjeta ya aprobada: repetido, no crea ni borra nada", () => {
  const estado = { tarjetas: { moto: aprobada("ABC12D", "t1") } };
  assert.equal(enviarCon(estado, PERFIL, {}), null);
  assert.equal(enviarCon(estado, PERFIL, { vehiculo: VEHICULO, enUso: true }), null);
  // Con otro envío sí la reemplaza (y borra la anterior).
  assert.deepEqual(enviarCon({ tarjetas: { moto: aprobada("ABC12D", "t0") } }, PERFIL, {}).borrar, ["tarjetas/u1/t0/"]);
});

test("la aprobada anterior de ese tipo se pierde y sus fotos se borran; la del otro tipo sigue", () => {
  const estado = { tarjetas: { moto: aprobada("ABC12D", "t0"), carro: aprobada("CAR123", "c0") } };
  const perfil = { ...PERFIL, tipoVehiculo: "carro", placa: "CAR123" };
  const r = enviarCon(estado, perfil, { vehiculo: { ...VEHICULO, placa: "NEW 99" }, enUso: false });
  assert.equal(r.estado.tarjetas.moto.envioId, "t1");
  assert.equal(r.estado.tarjetas.moto.placa, "NEW99");
  assert.equal("carro" in r.estado.tarjetas, false);
  assert.deepEqual(r.borrar, ["tarjetas/u1/t0/"]);
  // La del carro en uso sigue dando la marca.
  assert.equal(r.estado.tarjetaEnUso, true);
  // Cambiar la placa del vehículo en uso quita la marca.
  const enUso = enviarCon({ tarjetas: { moto: aprobada() } }, PERFIL, { vehiculo: { ...VEHICULO, placa: "NEW99" }, enUso: true });
  assert.equal(enUso.estado.tarjetaEnUso, false);
  // Una rechazada ya no tiene fotos: nada que borrar.
  const rechazada = { ...aprobada(), estado: "rechazada", frente: null, reverso: null };
  assert.deepEqual(enviarCon({ tarjetas: { moto: rechazada } }, PERFIL, {}).borrar, []);
});

// --- "Ser conductor" con la tarjeta suelta que ya tiene (respuesta 25, D-23, CA-38) ---

const registroCon = (estado, datos = {}) => enviarCon({ identidad: "validada", ...estado }, { rol: "cliente" }, { registro: true, vehiculo: VEHICULO, ...datos });

test("reenvío con la suelta en revisión: la reutiliza, vuelve al registro con su `enviadoEn` y sale de la lista", () => {
  const r = registroCon({ tarjetaSueltaDesde: 500, tarjetas: { moto: enRevision() } });
  assert.equal(r.reutiliza, true);
  assert.deepEqual(r.estado.tarjetas, { moto: { ...enRevision(), conRegistro: true, vehiculo: REVISADO } });
  assert.equal(r.estado.registro.tarjeta, "moto");
  assert.equal(r.estado.registro.origen, "app");
  assert.equal(r.estado.tarjetaSueltaDesde, BORRAR);
  assert.equal(r.estado.tarjetaEnUso, false);
  assert.equal(r.perfil.rol, "conductor");
  assert.equal(r.perfil.solicitudConductor, true);
  assert.deepEqual(r.borrar, []);
});

test("reenvío con la aprobada de la misma placa: la reutiliza sin tocarla y pone la marca", () => {
  const r = registroCon({ tarjetas: { moto: aprobada("ABC12D", "t1") } });
  assert.equal(r.reutiliza, true);
  // Solo se anota qué foto y modelo se revisan con el registro.
  assert.deepEqual(r.estado.tarjetas, { moto: { ...aprobada("ABC12D", "t1"), vehiculo: REVISADO } });
  assert.equal(r.estado.registro.tarjeta, "moto");
  assert.equal(r.estado.tarjetaEnUso, true);
  assert.deepEqual(r.borrar, []);
  // Ni aprobar ni rechazar el registro tocan una tarjeta ya aprobada.
  const despues = { identidad: "validada", registro: r.estado.registro, tarjetas: { moto: aprobada("ABC12D", "t1") } };
  for (const datos of [{ aprobado: true, tarjetaVista: "t1" }, { aprobado: true }, { rechazado: true, motivo: "x" }]) {
    assert.equal(porDecisionDeRegistro(despues, PERFIL, { uid: "u1", por: "a", borrar: BORRAR, ...datos }, AHORA), null, JSON.stringify(datos));
  }
});

test("reenvío con una tarjeta rechazada o de otra placa → tarjeta_cambiada", () => {
  const rechazada = { ...aprobada("ABC12D", "t1"), estado: "rechazada", frente: null, reverso: null };
  assert.throws(() => registroCon({ tarjetas: { moto: rechazada } }), codigo("tarjeta_cambiada"));
  assert.throws(() => registroCon({ tarjetas: { moto: enRevision() } }, { vehiculo: { ...VEHICULO, placa: "XYZ 99Z" } }), codigo("tarjeta_cambiada"));
  assert.throws(() => registroCon({ tarjetas: { moto: aprobada("XYZ99Z", "t1") } }), codigo("tarjeta_cambiada"));
});

test("'Ser conductor' con fotos nuevas y una suelta en revisión: la reemplaza y borra sus fotos; fuera del registro, tarjeta_en_revision", () => {
  const r = registroCon({ tarjetaSueltaDesde: 500, tarjetas: { moto: enRevision({}, "t0") } });
  assert.equal(r.reutiliza, false);
  assert.equal(r.estado.tarjetas.moto.envioId, "t1");
  assert.equal(r.estado.tarjetas.moto.conRegistro, true);
  assert.equal(r.estado.tarjetaSueltaDesde, BORRAR);
  assert.deepEqual(r.borrar, ["tarjetas/u1/t0/"]);
  assert.throws(() => enviarCon({ tarjetas: { moto: enRevision({}, "t0") } }, PERFIL, {}), codigo("tarjeta_en_revision"));
});

test("una suelta más antigua del otro vehículo sigue marcando desde cuándo hay tarjetas por revisar", () => {
  const r = enviarCon({ tarjetas: { carro: enRevision({ enviadoEn: 300, placa: "CAR1" }, "c1") } }, PERFIL, {});
  assert.equal(r.estado.tarjetaSueltaDesde, 300);
});

test("envío inválido → argumento; un administrador → no_validable", () => {
  for (const datos of [
    { envioId: "../t1" },
    { envioId: "" },
    { tipo: "bus" },
    { registro: true },
    { vehiculo: { ...VEHICULO, placa: "  " } },
    { vehiculo: { ...VEHICULO, foto: "" } },
  ]) {
    assert.throws(() => enviarCon({}, PERFIL, datos), codigo("argumento"), JSON.stringify(datos));
  }
  assert.throws(() => enviarCon({}, { rol: "admin", placa: "ABC12D" }, {}), codigo("no_validable"));
  assert.throws(() => enviarCon({}, null, { registro: true, vehiculo: VEHICULO }), codigo("no_validable"));
});

// --- Decisión de una tarjeta suelta (RF-40, RF-41, CA-38) ---

const SUELTA = { identidad: "validada", activadoEn: 7, intentosUsados: 1, tarjetaSueltaDesde: 500, tarjetas: { moto: enRevision() } };
const decidirCon = (estado, perfil, datos) =>
  decidirTarjeta(estado, perfil, { uid: "u1", tipo: "moto", envioId: "t1", por: "admin1", borrar: BORRAR, ...datos }, AHORA);

test("aprobar guarda tipo, placa, quién y cuándo y pone la marca si es el vehículo en uso", () => {
  const r = decidirCon(SUELTA, PERFIL, { decision: "aprobar" });
  assert.deepEqual(r.cambios, {
    tarjetas: { moto: { ...enRevision(), estado: "aprobada", decididoPor: "admin1", decididoEn: AHORA } },
    tarjetaEnUso: true,
    tarjetaSueltaDesde: BORRAR,
  });
  assert.deepEqual(r.decision, {
    envioId: "t1", decision: "aprobar", tipo: "tarjeta", vehiculo: "moto", placa: "ABC12D", motivo: null, por: "admin1", en: AHORA,
  });
  assert.deepEqual(r.borrar, []);
  assert.equal(r.aviso, "identidad_tarjeta_aprobada");
  // El vehículo en uso es otro: aprobada, sin la marca.
  assert.equal(decidirCon(SUELTA, { ...PERFIL, tipoVehiculo: "carro", placa: "CAR1" }, { decision: "aprobar" }).cambios.tarjetaEnUso, false);
});

test("rechazar exige motivo, la deja por corregir y borra sus fotos; no toca identidad, intentos, activación ni la otra tarjeta", () => {
  const estado = { ...SUELTA, tarjetas: { ...SUELTA.tarjetas, carro: aprobada("CAR1", "c0") } };
  const r = decidirCon(estado, PERFIL, { decision: "rechazar", motivo: " Foto borrosa " });
  assert.deepEqual(Object.keys(r.cambios).sort(), ["tarjetaEnUso", "tarjetaSueltaDesde", "tarjetas"]);
  assert.deepEqual(Object.keys(r.cambios.tarjetas), ["moto"]);
  assert.deepEqual(r.cambios.tarjetas.moto, {
    ...enRevision(), estado: "rechazada", frente: null, reverso: null,
    rechazo: { motivo: "Foto borrosa", por: "admin1", en: AHORA }, decididoPor: "admin1", decididoEn: AHORA,
  });
  assert.deepEqual(r.borrar, ["tarjetas/u1/t1/"]);
  assert.equal(r.decision.motivo, "Foto borrosa");
  assert.equal(r.aviso, "identidad_tarjeta_rechazada");
  assert.throws(() => decidirCon(SUELTA, PERFIL, { decision: "rechazar", motivo: "  " }), codigo("argumento"));
  assert.throws(() => decidirCon(SUELTA, PERFIL, { decision: "otra", motivo: "x" }), codigo("argumento"));
});

test("vale la primera decisión: ya decidida, otro envío o sin tarjeta → ya_resuelto", () => {
  const ya = { tarjetas: { moto: aprobada("ABC12D", "t1") } };
  assert.throws(() => decidirCon(ya, PERFIL, { decision: "rechazar", motivo: "x" }), codigo("ya_resuelto"));
  assert.throws(() => decidirCon(SUELTA, PERFIL, { decision: "aprobar", envioId: "t9" }), codigo("ya_resuelto"));
  assert.throws(() => decidirCon(SUELTA, PERFIL, { decision: "aprobar", tipo: "carro" }), codigo("ya_resuelto"));
  assert.throws(() => decidirCon(null, PERFIL, { decision: "aprobar" }), codigo("ya_resuelto"));
});

// --- La tarjeta del registro (D-19, D-29) ---

const CON_REGISTRO = {
  identidad: "validada",
  registro: { pendiente: true, tarjeta: "moto" },
  tarjetas: { moto: enRevision({ conRegistro: true }) },
};
const porRegistro = (estado, datos) =>
  porDecisionDeRegistro(estado, PERFIL, { uid: "u1", por: "admin1", borrar: BORRAR, ...datos }, AHORA);

test("registro aprobado con `tarjetaVista` = su envío → tarjeta aprobada y marca", () => {
  const r = porRegistro(CON_REGISTRO, { aprobado: true, tarjetaVista: "t1" });
  assert.equal(r.cambios.tarjetas.moto.estado, "aprobada");
  assert.equal(r.cambios.tarjetas.moto.decididoPor, "admin1");
  assert.equal(r.cambios.tarjetaEnUso, true);
  assert.equal(r.decision.tipo, "tarjeta");
  assert.deepEqual(r.borrar, []);
});

test("sin `tarjetaVista` (panel 1.0.13), con otro envío o sin aprobar el registro → sigue en revisión, suelta (respuesta 23)", () => {
  for (const datos of [{ aprobado: true }, { aprobado: true, tarjetaVista: "t9" }, { tarjetaVista: "t1" }]) {
    const r = porRegistro(CON_REGISTRO, datos);
    assert.deepEqual(r.cambios.tarjetas.moto, { ...enRevision(), conRegistro: false }, JSON.stringify(datos));
    assert.equal(r.cambios.tarjetaSueltaDesde, 500);
    assert.equal(r.cambios.tarjetaEnUso, false);
    assert.equal(r.decision, null);
    assert.deepEqual(r.borrar, []);
  }
});

test("registro rechazado → tarjeta rechazada con el motivo y sus fotos a borrar (RF-16, RF-33, D-29)", () => {
  const r = porRegistro(CON_REGISTRO, { rechazado: true, motivo: "La placa no coincide" });
  assert.equal(r.cambios.tarjetas.moto.estado, "rechazada");
  assert.deepEqual(r.cambios.tarjetas.moto.rechazo, { motivo: "La placa no coincide", por: "admin1", en: AHORA });
  assert.equal(r.cambios.tarjetas.moto.frente, null);
  assert.deepEqual(r.borrar, ["tarjetas/u1/t1/"]);
  assert.equal(r.decision.decision, "rechazar");
  assert.throws(() => porRegistro(CON_REGISTRO, { rechazado: true, motivo: " " }), codigo("argumento"));
});

test("registro sin tarjeta (1.0.13), o su tarjeta ya decidida o suelta → nada que hacer", () => {
  assert.equal(porRegistro({ ...CON_REGISTRO, registro: { pendiente: true, tarjeta: null } }, { aprobado: true, tarjetaVista: "t1" }), null);
  assert.equal(porRegistro({ ...CON_REGISTRO, tarjetas: { moto: aprobada("ABC12D", "t1") } }, { aprobado: true, tarjetaVista: "t1" }), null);
  assert.equal(porRegistro({ ...CON_REGISTRO, tarjetas: { moto: enRevision() } }, { rechazado: true, motivo: "x" }), null);
  assert.equal(porRegistro(null, { aprobado: true }), null);
});

// --- Pérdidas por cambios del perfil (D-31, RF-40, CA-37) ---

const perdidas = (antes, despues, estado) => perdidasPorPerfil(antes, despues, estado, { uid: "u1", borrar: BORRAR });
const CON_MOTO = { tarjetaEnUso: true, tarjetas: { moto: aprobada() } };
const conMoto = (moto, raiz = {}) => ({ ...PERFIL, ...raiz, vehiculos: { moto: { ...MOTO, ...moto } } });

test("placa cambiada en `vehiculos` o en la raíz del vehículo en uso → pierde la tarjeta y se borran sus fotos", () => {
  for (const despues of [conMoto({ placa: "XYZ99Z" }, { placa: "XYZ99Z" }), conMoto({ placa: "XYZ99Z" }), conMoto({}, { placa: "XYZ99Z" })]) {
    const r = perdidas(PERFIL, despues, CON_MOTO);
    assert.deepEqual(r.cambios, { tarjetas: { moto: null }, tarjetaEnUso: false }, JSON.stringify(despues));
    assert.deepEqual(r.borrar, ["tarjetas/u1/t0/"]);
  }
});

test("vehículo borrado → pierde la aprobada y descarta la que está en revisión, con sus fotos", () => {
  const sinMoto = { ...PERFIL, tipoVehiculo: "carro", placa: "CAR1", vehiculos: { carro: { placa: "CAR1", foto: "f" } } };
  assert.deepEqual(perdidas(PERFIL, sinMoto, CON_MOTO).borrar, ["tarjetas/u1/t0/"]);
  const enRev = { tarjetaSueltaDesde: 500, tarjetas: { moto: enRevision() } };
  const r = perdidas(PERFIL, sinMoto, enRev);
  assert.deepEqual(r.cambios, { tarjetas: { moto: null }, tarjetaEnUso: false, tarjetaSueltaDesde: BORRAR });
  assert.deepEqual(r.borrar, ["tarjetas/u1/t1/"]);
});

test("en revisión con la placa cambiada: sigue en revisión (D-31)", () => {
  assert.equal(perdidas(PERFIL, conMoto({ placa: "XYZ99Z" }, { placa: "XYZ99Z" }), { tarjetas: { moto: enRevision() } }), null);
});

test("color o solo mayúsculas y espacios no la quitan ni la devuelven a revisión", () => {
  for (const despues of [conMoto({ color: "Rojo", modelo: " PULSAR " }), conMoto({ placa: "abc12d" }, { placa: " abc12d" }), conMoto({ foto: "", modelo: "" })]) {
    assert.equal(perdidas(PERFIL, despues, CON_MOTO), null, JSON.stringify(despues));
  }
});

test("otra foto u otro modelo de un vehículo aprobado: vuelve a revisión con la misma tarjeta, sin tocar el otro", () => {
  const carro = aprobada("CAR1", "c0");
  const estado = { tarjetaEnUso: true, tarjetas: { moto: { ...aprobada(), vehiculo: REVISADO }, carro } };
  for (const cambio of [{ foto: "https://v/otra" }, { modelo: "NS 200" }]) {
    const despues = conMoto(cambio);
    const r = perdidasPorPerfil(PERFIL, despues, estado, { uid: "u1", borrar: BORRAR }, AHORA);
    assert.deepEqual(Object.keys(r.cambios.tarjetas), ["moto"]);
    const moto = r.cambios.tarjetas.moto;
    assert.deepEqual([moto.estado, moto.envioId, moto.frente, moto.enviadoEn, moto.cambioVehiculo, moto.decididoPor],
      ["en_revision", "t0", fotos("t0").frente, AHORA, true, null]);
    assert.deepEqual([r.cambios.tarjetaEnUso, r.cambios.tarjetaSueltaDesde, r.borrar, r.revisar], [false, AHORA, [], ["moto"]]);

    // El mismo evento otra vez, o repetido después de aprobarla: nada.
    const enRev = { ...estado, tarjetas: { moto, carro } };
    assert.equal(perdidas(PERFIL, despues, enRev), null);
    const ok = decidirTarjeta(enRev, despues, { uid: "u1", tipo: "moto", envioId: "t0", decision: "aprobar", por: "a" }, 2000).cambios;
    assert.equal(ok.tarjetaEnUso, true);
    assert.equal(ok.tarjetas.moto.cambioVehiculo, false);
    assert.equal(perdidas(PERFIL, despues, { tarjetas: { moto: ok.tarjetas.moto, carro } }), null);
  }
});

test("solo la raíz del vehículo en uso (lo que ve el cliente): también vuelve a revisión", () => {
  const estado = { tarjetas: { moto: { ...aprobada(), vehiculo: REVISADO } } };
  for (const raiz of [{ fotoVehiculo: "https://v/otra" }, { modeloVehiculo: "NS 200" }, { modeloVehiculo: "NS 200", tipoVehiculo: "" }]) {
    assert.deepEqual(perdidas(PERFIL, conMoto({}, raiz), estado).revisar, ["moto"], JSON.stringify(raiz));
  }
  // La raíz es del otro vehículo: no cuenta para la moto.
  assert.equal(perdidas(PERFIL, conMoto({}, { tipoVehiculo: "carro", placa: "CAR1", fotoVehiculo: "https://v/carro", modeloVehiculo: "Spark" }), estado), null);
});

test("una aprobada reutilizada en un registro por decidir vuelve a revisión con él", () => {
  const estado = { registro: { pendiente: true, tarjeta: "moto" }, tarjetas: { moto: { ...aprobada(), vehiculo: REVISADO } } };
  const otra = conMoto({ foto: "https://v/otra" });
  const r = perdidas(PERFIL, otra, estado);
  assert.deepEqual([r.cambios.tarjetas.moto.conRegistro, "tarjetaSueltaDesde" in r.cambios], [true, false]);
  assert.equal(perdidas(PERFIL, otra, { ...estado, activadoEn: 1 }).cambios.tarjetas.moto.conRegistro, false);
  assert.equal(perdidas(PERFIL, otra, { ...estado, registro: { pendiente: false, tarjeta: "moto" } }).cambios.tarjetas.moto.conRegistro, false);
});

test("solo se decide el vehículo que mostró la revisión; al aprobar queda anotado", () => {
  const estado = { tarjetas: { moto: enRevision({ vehiculo: REVISADO }) } };
  const datos = { uid: "u1", tipo: "moto", envioId: "t1", decision: "aprobar", por: "a" };
  const otra = conMoto({ foto: "https://v/otra" });
  const visto = { foto: "https://v/moto", modelo: " PULSAR " };
  assert.throws(() => decidirTarjeta(estado, otra, { ...datos, visto }, AHORA), codigo("vehiculo_cambiado"));
  assert.throws(() => decidirTarjeta(estado, otra, { ...datos, decision: "rechazar", motivo: "x", visto }, AHORA), codigo("vehiculo_cambiado"));
  assert.ok(decidirTarjeta(estado, PERFIL, { ...datos, visto }, AHORA));
  // Vio la nueva antes de que llegara el evento del perfil: no la devuelve.
  const ok = decidirTarjeta(estado, otra, { ...datos, visto: { ...visto, foto: "https://v/otra" } }, AHORA).cambios;
  assert.equal(perdidas(PERFIL, otra, ok), null);
  // Panel anterior: sin comprobar.
  assert.ok(decidirTarjeta(estado, otra, datos, AHORA));
});

test("reintento con el modelo, la foto o el color corregidos: solo se guarda el vehículo", () => {
  for (const tarjeta of [enRevision(), aprobada("ABC12D", "t1")]) {
    const estado = { tarjetas: { moto: tarjeta } };
    for (const cambio of [{ modelo: "NS 200" }, { foto: "https://v/otra" }, { color: "Rojo" }]) {
      const r = enviarCon(estado, PERFIL, { vehiculo: { ...VEHICULO, ...cambio }, enUso: true });
      assert.deepEqual([r.repetido, r.estado, r.borrar], [true, {}, []]);
      const [campo, valor] = Object.entries(cambio)[0];
      assert.equal(r.perfil.vehiculos.moto[campo], valor);
      assert.equal("solicitudConductor" in r.perfil, false);
    }
    assert.equal(enviarCon(estado, PERFIL, { vehiculo: { ...VEHICULO, placa: "OTR99Z" } }), null);
  }
});

test("cambia mientras está en revisión: sigue en revisión; aprobada sin ver el cambio, vuelve", () => {
  const otra = conMoto({ foto: "https://v/otra" });
  const r = perdidas(PERFIL, otra, { tarjetas: { moto: enRevision({ vehiculo: REVISADO }) } });
  assert.deepEqual([r.cambios.tarjetas.moto.estado, r.cambios.tarjetas.moto.vehiculo.foto, r.revisar], ["en_revision", "https://v/otra", []]);
  // La aprobaron antes de que llegara el evento: lo revisado no era eso.
  assert.deepEqual(perdidas(PERFIL, otra, { tarjetas: { moto: { ...aprobada(), vehiculo: REVISADO } } }).revisar, ["moto"]);
});

test("poner en uso el otro vehículo no le quita la tarjeta al primero", () => {
  const ambos = { ...PERFIL, vehiculos: { moto: MOTO, carro: { placa: "CAR1", foto: "f" } } };
  assert.equal(perdidas(ambos, { ...ambos, tipoVehiculo: "carro", placa: "CAR1" }, CON_MOTO), null);
});

test("perfil viejo sin `vehiculos`: cuenta la raíz", () => {
  const viejo = { rol: "conductor", placa: "ABC12D" };
  assert.deepEqual(perdidas(viejo, { ...viejo, placa: "OTRA1" }, CON_MOTO).borrar, ["tarjetas/u1/t0/"]);
  assert.equal(perdidas(viejo, { ...viejo, nombre: "Ana" }, CON_MOTO), null);
});

test("perfil viejo: añadir el otro vehículo no le quita la tarjeta al de la raíz", () => {
  const viejo = { rol: "conductor", tipoVehiculo: "moto", placa: "ABC12D", fotoVehiculo: "f", modeloVehiculo: "Pulsar" };
  const conCarro = { ...viejo, vehiculos: { carro: { placa: "CAR1", foto: "f" } } };
  assert.equal(perdidas(viejo, conCarro, CON_MOTO), null);
  assert.equal(placaDe(conCarro, "moto"), "ABC12D");
  assert.equal(perdidas({ ...viejo, tipoVehiculo: undefined }, { ...conCarro, tipoVehiculo: undefined }, CON_MOTO), null);
  // Y puede enviar otra vez la de la moto.
  assert.equal(enviarCon({}, conCarro, {}).estado.tarjetas.moto.placa, "ABC12D");
  // Sin tipo, la raíz no vale por el otro si ya es la placa de uno.
  assert.equal(placaDe({ placa: "CAR1", vehiculos: { carro: { placa: "car 1" } } }, "moto"), null);
});

test("sin tarjetas o sin perfil después (cuenta eliminada) → nada", () => {
  assert.equal(perdidas(PERFIL, conMoto({ placa: "XYZ" }), {}), null);
  assert.equal(perdidas(PERFIL, conMoto({ placa: "XYZ" }), null), null);
  assert.equal(perdidas(PERFIL, null, CON_MOTO), null);
});

// --- Fotos sin envío (D-25, RF-39, CA-34) ---

test("huérfanas: sin `registrado` y con más de 1 h; con la marca, nunca; solo en `tarjetas/`", () => {
  const archivo = (name, hace, registrado) => ({
    name,
    metadata: { timeCreated: new Date(AHORA * 1000 - hace).toISOString(), ...(registrado ? { metadata: { registrado: "1" } } : {}) },
  });
  const ahora = AHORA * 1000;
  const lista = [
    archivo("tarjetas/u1/t1/frente.jpg", 2 * HORA, false),
    archivo("tarjetas/u1/t1/reverso.jpg", 30 * 60 * 1000, false),
    archivo("tarjetas/u1/t2/frente.jpg", 48 * HORA, true),
    archivo("validaciones/u1/e1/1.jpg", 48 * HORA, false),
    { name: "tarjetas/u1/t3/frente.jpg", metadata: {} },
  ];
  assert.deepEqual(huerfanas(lista, ahora), ["tarjetas/u1/t1/frente.jpg"]);
  assert.deepEqual(huerfanas([], ahora), []);
});

// --- Avisos (D-30) ---

test("avisos de la tarjeta: textos de RF-25, sin rutas ni enlaces", () => {
  assert.deepEqual(aviso("identidad_tarjeta_aprobada", { vehiculo: "carro" }), {
    title: "Tarjeta de propiedad aprobada",
    body: "Tu vehículo quedó aprobado en Ride.",
  });
  assert.equal(aviso("identidad_tarjeta_aprobada", { vehiculo: "moto" }).body, "Tu vehículo quedó aprobado en Ride.");
  assert.deepEqual(aviso("identidad_tarjeta_rechazada", {}), {
    title: "Revisa tu tarjeta de propiedad",
    body: "Abre Ride para ver qué corregir.",
  });
  for (const tipo of ["identidad_tarjeta_aprobada", "identidad_tarjeta_rechazada"]) {
    const a = aviso(tipo, { vehiculo: "moto" });
    assert.ok(!/tarjetas\/|https?:|membres|comisi|saldo|pago/i.test(`${a.title} ${a.body}`), tipo);
  }
  assert.throws(() => aviso("otro", {}), codigo("argumento"));
});

test("falta la tarjeta: la del registro no quedó aprobada, o la exigencia encendida sin la marca", () => {
  const conTarjeta = { registro: { tarjeta: "moto" } };
  const suelta = { tarjetas: { moto: enRevision() }, tarjetaEnUso: false };
  const aprobadaYEnUso = { tarjetas: { moto: aprobada() }, tarjetaEnUso: true };
  // La del registro sigue en revisión (panel 1.0.13 sin `tarjetaVista`): con o sin exigencia.
  assert.equal(faltaTarjeta({ exigirTarjeta: false }, conTarjeta, suelta), true);
  assert.equal(faltaTarjeta(null, conTarjeta, suelta), true);
  assert.equal(faltaTarjeta({ exigirTarjeta: true }, conTarjeta, suelta), true);
  // Aprobada (con el registro o reutilizada): el texto de hoy.
  assert.equal(faltaTarjeta({ exigirTarjeta: true }, conTarjeta, aprobadaYEnUso), false);
  assert.equal(faltaTarjeta({ exigirTarjeta: false }, conTarjeta, aprobadaYEnUso), false);
  // Registro sin tarjeta (versión vieja): solo cuenta la exigencia.
  assert.equal(faltaTarjeta({ exigirTarjeta: true }, {}, { tarjetaEnUso: false }), true);
  assert.equal(faltaTarjeta({ exigirTarjeta: true }, {}, {}), true);
  assert.equal(faltaTarjeta({ exigirTarjeta: true }, {}, { tarjetaEnUso: true }), false);
  assert.equal(faltaTarjeta({ exigirTarjeta: false }, {}, { tarjetaEnUso: false }), false);
  assert.equal(faltaTarjeta(null, null, {}), false);
});

// --- Revisión del 2026-12-25 ---

test("'Ser conductor' ya activado: la tarjeta va suelta, para que salga en la lista", () => {
  const datos = { uid: "u1", envioId: "n1", tipo: "moto", registro: true, vehiculo: MOTO, borrar: BORRAR };
  const activo = { identidad: "validada", activadoEn: 1 };
  const r = envioTarjeta(activo, PERFIL, datos, AHORA);
  assert.deepEqual([r.estado.registro.pendiente, r.estado.tarjetas.moto.conRegistro, r.estado.tarjetaSueltaDesde], [false, false, AHORA]);
  // La suelta que se reutiliza, igual.
  const reusa = envioTarjeta({ ...activo, tarjetas: { moto: enRevision() }, tarjetaSueltaDesde: 500 }, PERFIL, { ...datos, envioId: "t1" }, AHORA);
  assert.deepEqual([reusa.reutiliza, reusa.estado.tarjetas.moto.conRegistro, reusa.estado.tarjetaSueltaDesde], [true, false, 500]);
});

test("un registro nuevo suelta la tarjeta que llevaba el anterior", () => {
  const estado = { identidad: "validada", registro: { pendiente: true, tarjeta: "carro" }, tarjetas: { carro: enRevision({ conRegistro: true, placa: "CAR123" }, "c1") } };
  const r = envioTarjeta(estado, PERFIL, { uid: "u1", envioId: "n1", tipo: "moto", registro: true, vehiculo: MOTO, borrar: BORRAR }, AHORA);
  assert.deepEqual([r.estado.tarjetas.carro.conRegistro, r.estado.tarjetas.moto.conRegistro, r.estado.tarjetaSueltaDesde], [false, true, 500]);
  // Uno de la 1.0.13, sin tarjeta.
  const s = soltarDelRegistro(estado, PERFIL, { borrar: BORRAR });
  assert.deepEqual([s.tarjetas.carro.conRegistro, s.tarjetaSueltaDesde], [false, 500]);
  assert.equal(soltarDelRegistro({ tarjetas: { moto: aprobada() } }, PERFIL), null);
});

test("rechazar el registro por la tarjeta también rechaza la aprobada que reutilizó; por otra causa, no", () => {
  const estado = { registro: { pendiente: true, tarjeta: "moto" }, tarjetas: { moto: aprobada() }, tarjetaEnUso: true };
  const datos = { uid: "u1", rechazado: true, motivo: "Es de otro", por: "a", borrar: BORRAR };
  const r = porDecisionDeRegistro(estado, PERFIL, { ...datos, porTarjeta: true }, AHORA);
  assert.deepEqual([r.cambios.tarjetas.moto.estado, r.cambios.tarjetaEnUso, r.borrar], ["rechazada", false, ["tarjetas/u1/t0/"]]);
  assert.equal(porDecisionDeRegistro(estado, PERFIL, datos, AHORA), null);
  assert.equal(porDecisionDeRegistro(estado, PERFIL, { ...datos, rechazado: false, aprobado: true, porTarjeta: true }, AHORA), null);
});

test("aviso de tarjeta aprobada sin el registro aprobado: no dice que el vehículo quedó aprobado", () => {
  assert.match(aviso("identidad_tarjeta_aprobada", { activado: false }).body, /falta aprobar tu registro/);
  assert.equal(aviso("identidad_tarjeta_aprobada", { activado: true }).body, "Tu vehículo quedó aprobado en Ride.");
});
