// Correr: cd functions && node --test
// La concurrencia (CA-34) va aparte, contra el emulador: `npm run test:emulador`.

const test = require("node:test");
const assert = require("node:assert/strict");

const {
  MENSAJES,
  normalizarEstado,
  revisarAbierta,
  revisarValor,
  revisarHabilitado,
  revisarConductor,
  ofertaVigente,
  copiaConductor,
  copiaDeOferta,
  calificacionDeViajes,
  cambiosAceptar,
  cambiosContraoferta,
  cambiosAceptarContraoferta,
} = require("./asignacion");

const AHORA = Date.UTC(2026, 11, 22, 15);
const HORA = 60 * 60 * 1000;
const ts = (ms) => ({ toMillis: () => ms });

/** Lanza un HttpsError con `details.motivo` = [motivo] (y lo devuelve). */
function motivoDe(fn) {
  try {
    fn();
  } catch (e) {
    assert.equal(e.code, "failed-precondition");
    return e.details;
  }
  assert.fail("no lanzó");
}

const validado = (extra = {}) => ({
  identidad: "validada",
  activadoEn: Date.UTC(2026, 11, 1),
  saldo: 10000,
  primeraCarreraUsada: "s0",
  fotoAprobadaUrl: "https://aprobada/foto.jpg",
  ...extra,
});
const abierta = (total, extra = {}) => ({ estado: "buscando", tarifa: { total }, cliente: { id: "cli" }, ...extra });

test("normaliza como SolicitudEstado de la app", () => {
  assert.equal(normalizarEstado("Buscando"), "buscando");
  assert.equal(normalizarEstado("pending"), "buscando");
  assert.equal(normalizarEstado("en_camino"), "en camino");
  assert.equal(normalizarEstado("assigned"), "asignado");
  assert.equal(normalizarEstado("finalizado"), "completado");
  assert.equal(normalizarEstado("sin_respuesta"), "sin respuesta");
  assert.equal(normalizarEstado(undefined), "");
});

test("solicitud que ya no busca o borrada → no_disponible", () => {
  assert.equal(motivoDe(() => revisarAbierta(undefined)).motivo, "no_disponible");
  assert.equal(motivoDe(() => revisarAbierta(abierta(12000, { estado: "asignado" }))).motivo, "no_disponible");
  assert.doesNotThrow(() => revisarAbierta(abierta(12000, { estado: "pendiente" })));
  assert.doesNotThrow(() => revisarAbierta({ status: "buscando" }));
});

test("valor visto distinto → valor_cambio con el valor nuevo (RF-55)", () => {
  const d = motivoDe(() => revisarValor(abierta(7000), 12000));
  assert.deepEqual(d, { motivo: "valor_cambio", valorNuevo: 7000 });
  assert.equal(motivoDe(() => revisarValor(abierta(7000), undefined)).motivo, "valor_cambio");
  assert.equal(revisarValor(abierta(7000), 7000), 7000);
  assert.equal(revisarValor(abierta("7000"), 7000), 7000);
});

test("sin saldo → saldo con saldoExigido (RF-19, CA-11, CA-12)", () => {
  const d = motivoDe(() => revisarConductor({ estado: validado({ saldo: 2000 }), valor: 50000, ahora: AHORA }));
  assert.deepEqual(d, { motivo: "saldo", saldoExigido: 2500 });
  assert.doesNotThrow(() => revisarConductor({ estado: validado({ saldo: 2500 }), valor: 50000, ahora: AHORA }));
  assert.doesNotThrow(() => revisarConductor({ estado: validado({ saldo: 2000 }), valor: 20000, ahora: AHORA }));
  assert.equal(motivoDe(() => revisarConductor({ estado: validado({ saldo: 1999 }), valor: 12000, ahora: AHORA })).motivo, "saldo");
});

test("primera carrera sin saldo: se acepta y queda marcada como primera (RF-18)", () => {
  const r = revisarConductor({ estado: validado({ saldo: 0, primeraCarreraUsada: null }), valor: 50000, ahora: AHORA, solicitudId: "s9" });
  assert.equal(r.primera, true);
  assert.equal(r.cambios.carreraActiva.id, "s9");
  assert.equal(r.cambios.carreraActiva.valor, 50000);
  assert.equal(r.cambios.carreraActiva.primera, true);
  assert.equal(r.cambios.carreraActiva.fallos, 0);
  assert.ok(r.cambios.carreraActiva.asignadaEn, "fecha del servidor (RF-63)");
  assert.equal(r.movimiento, null);
});

test("sin la identidad validada → identidad con su estado, en las dos fases (D-15, 002 RF-46)", () => {
  const casos = [[undefined, "sin_validar"], [{ saldo: 50000 }, "sin_validar"]];
  for (const identidad of ["sin_validar", "en_revision", "rechazada", "bloqueada"]) {
    casos.push([validado({ identidad }), identidad]);
  }
  for (const [estado, identidad] of casos) {
    for (const previa of [false, true]) {
      const e = (() => {
        try {
          revisarConductor({ estado, valor: 12000, ahora: AHORA, previa });
        } catch (err) {
          return err;
        }
        assert.fail("no lanzó");
      })();
      assert.equal(e.code, "failed-precondition");
      assert.deepEqual(e.details, { motivo: "identidad", identidad }, `${identidad} previa=${previa}`);
      assert.equal(e.message, "Valida tu identidad para aceptar solicitudes");
    }
  }
});

test("validado en pausa o deshabilitado en la copia → no_habilitado (CA-34)", () => {
  for (const estado of [validado({ deshabilitado: true }), validado({ pausadoHasta: ts(AHORA + HORA) })]) {
    for (const previa of [false, true]) {
      assert.equal(motivoDe(() => revisarConductor({ estado, valor: 12000, ahora: AHORA, previa })).motivo, "no_habilitado");
    }
  }
});

test("fase previa sin copia: deshabilitado en usuarios o pausa en sanciones → no_habilitado (D-14, D-17)", () => {
  assert.equal(motivoDe(() => revisarHabilitado({ deshabilitado: true }, null, AHORA)).motivo, "no_habilitado");
  assert.equal(motivoDe(() => revisarHabilitado({}, { bloqueadoHasta: ts(AHORA + HORA) }, AHORA)).motivo, "no_habilitado");
  // La membresía ya no cuenta: vencida o sin ella, pasa.
  assert.doesNotThrow(() => revisarHabilitado({ membresia: "vencida", membresiaVence: ts(AHORA - HORA) }, null, AHORA));
  assert.doesNotThrow(() => revisarHabilitado(undefined, undefined, AHORA));
  assert.doesNotThrow(() => revisarHabilitado({ deshabilitado: false }, { bloqueadoHasta: ts(AHORA - HORA) }, AHORA));
});

test("fase previa: validado con $0 acepta; carreraActiva con previa y sin primera (D-14, D-16)", () => {
  for (const primeraCarreraUsada of ["s0", null]) {
    const r = revisarConductor({ estado: validado({ saldo: 0, primeraCarreraUsada }), valor: 50000, ahora: AHORA,
      previa: true, solicitudId: "s9" });
    assert.equal(r.primera, false);
    assert.equal(r.movimiento, null);
    assert.equal(r.cambios.carreraActiva.id, "s9");
    assert.equal(r.cambios.carreraActiva.previa, true);
    assert.equal(r.cambios.carreraActiva.primera, false);
    assert.equal(r.cambios.carreraActiva.fallos, 0);
    assert.ok(r.cambios.carreraActiva.asignadaEn);
    assert.equal(r.cambios.saldo, undefined);
    assert.equal(r.cambios.primeraCarreraUsada, undefined);
  }
  // En modo nuevo no se marca como previa.
  assert.equal(revisarConductor({ estado: validado(), valor: 12000, ahora: AHORA, solicitudId: "s9" })
    .cambios.carreraActiva.previa, undefined);
});

test("fase previa: valor cambiado y otra carrera activa se rechazan igual (RF-55, RF-56)", () => {
  assert.equal(motivoDe(() => revisarValor(abierta(7000), 12000)).motivo, "valor_cambio");
  const conActiva = validado({ saldo: 0, carreraActiva: { id: "s1", valor: 12000, primera: false, previa: true } });
  assert.equal(motivoDe(() => revisarConductor({ estado: conActiva, valor: 12000, ahora: AHORA, previa: true,
    pendiente: { estado: "en camino" } })).motivo, "carrera_activa");
  assert.equal(motivoDe(() => revisarConductor({ estado: validado({ saldo: 0 }), valor: 12000, ahora: AHORA, previa: true,
    otraActiva: true })).motivo, "carrera_activa");
});

test("pendiente de la fase previa completada: se suelta sin cobrar, también tras la entrada en vigor (D-16)", () => {
  const activa = { id: "s1", valor: 12000, primera: false, previa: true, asignadaEn: ts(AHORA - HORA) };
  const pendiente = { estado: "completado", datos: { tarifa: { total: 12000 } } };
  for (const desde of [null, AHORA - 2 * HORA]) {
    const estado = validado({ saldo: 2000, primeraCarreraUsada: null, carreraActiva: activa });
    const r = revisarConductor({ estado, valor: 12000, ahora: AHORA, pendiente, desde, solicitudId: "s2" });
    assert.equal(r.movimiento, null, String(desde));
    assert.equal(r.cambios.saldo, undefined);
    assert.equal(r.cambios.primeraCarreraUsada, undefined);
    assert.equal(r.cambios.carreraActiva.id, "s2");
    // La primera sigue disponible: esta es su primera del modo nuevo.
    assert.equal(r.primera, true);
  }
});

test("ningún rechazo por membresía", () => {
  assert.equal(MENSAJES.membresia, undefined);
  assert.equal(MENSAJES.identidad, "Valida tu identidad para aceptar solicitudes");
});

test("004: con la exigencia de tarjeta, sin la marca o con otra placa en el perfil → tarjeta (D-21)", () => {
  assert.equal(MENSAJES.tarjeta, "Sube la tarjeta de propiedad de tu vehículo para aceptar solicitudes");
  const config = { exigirTarjeta: true };
  const perfil = { rol: "conductor", tipoVehiculo: "moto", placa: "abc 12d" };
  const conMarca = validado({ tarjetaEnUso: true, tarjetas: { moto: { estado: "aprobada", placa: "ABC12D" } } });
  for (const previa of [false, true]) {
    assert.equal(motivoDe(() => revisarConductor({ estado: validado(), valor: 12000, ahora: AHORA, previa, config, perfil })).motivo, "tarjeta");
    assert.equal(motivoDe(() => revisarConductor({ estado: conMarca, valor: 12000, ahora: AHORA, previa, config,
      perfil: { ...perfil, placa: "XYZ99Z" } })).motivo, "tarjeta");
    assert.doesNotThrow(() => revisarConductor({ estado: conMarca, valor: 12000, ahora: AHORA, previa, config, perfil }));
    // Apagada: como hoy.
    assert.doesNotThrow(() => revisarConductor({ estado: validado(), valor: 12000, ahora: AHORA, previa, config: {}, perfil }));
  }
});

test("con otra carrera activa → carrera_activa (RF-56)", () => {
  const conActiva = validado({ carreraActiva: { id: "s1", valor: 12000, primera: false } });
  assert.equal(motivoDe(() => revisarConductor({ estado: conActiva, valor: 12000, ahora: AHORA,
    pendiente: { estado: "en ruta" } })).motivo, "carrera_activa");
  // Asignada antes del modo nuevo (sin `carreraActiva`), la encuentra la consulta.
  assert.equal(motivoDe(() => revisarConductor({ estado: validado(), valor: 12000, ahora: AHORA, otraActiva: true })).motivo,
    "carrera_activa");
});

test("comisión pendiente: cuenta ya descontada y se liquida al aceptar (RF-68, CA-34)", () => {
  const estado = validado({ saldo: 2500, carreraActiva: { id: "s1", valor: 12000, primera: false, asignadaEn: ts(AHORA - HORA) } });
  const pendiente = { estado: "completado", datos: { tarifa: { total: 12000 } } };
  // 2.500 − 600 = 1.900 < 2.000
  assert.deepEqual(motivoDe(() => revisarConductor({ estado, valor: 12000, ahora: AHORA, pendiente, desde: AHORA - 2 * HORA })),
    { motivo: "saldo", saldoExigido: 2000 });

  const r = revisarConductor({ estado: { ...estado, saldo: 5000 }, valor: 12000, ahora: AHORA, pendiente,
    desde: AHORA - 2 * HORA, solicitudId: "s2" });
  assert.equal(r.movimiento.id, "comision_s1");
  assert.equal(r.movimiento.datos.monto, -600);
  assert.equal(r.cambios.saldo, 4400);
  assert.equal(r.cambios.carreraActiva.id, "s2");
  assert.equal(r.primera, false);
});

test("pendiente sin valor legible: no bloquea; se liquida en $0 y queda para revisión", () => {
  const estado = validado({ saldo: 5000, carreraActiva: { id: "s1", valor: 12000, primera: false, asignadaEn: ts(AHORA - HORA) } });
  const r = revisarConductor({ estado, valor: 12000, ahora: AHORA, pendiente: { estado: "completado", datos: {} },
    desde: AHORA - 2 * HORA, solicitudId: "s2" });
  assert.equal(r.movimiento.id, "comision_s1");
  assert.equal(r.movimiento.datos.monto, 0);
  assert.equal(r.movimiento.datos.revisar, true);
  assert.equal(r.cambios.porRevisar, true);
  assert.equal(r.cambios.saldo, 5000);
  assert.equal(r.cambios.carreraActiva.id, "s2");
});

test("primera pendiente sin marcar: cuenta gastada y se marca al aceptar (RF-68)", () => {
  const estado = validado({ saldo: 3000, primeraCarreraUsada: null,
    carreraActiva: { id: "s1", valor: 12000, primera: true, asignadaEn: ts(AHORA - HORA) } });
  const r = revisarConductor({ estado, valor: 12000, ahora: AHORA, pendiente: { estado: "completado", datos: { tarifa: { total: 12000 } } },
    desde: AHORA - 2 * HORA, solicitudId: "s2" });
  assert.equal(r.cambios.primeraCarreraUsada, "s1");
  assert.equal(r.movimiento.datos.tipo, "primera_carrera");
  assert.equal(r.primera, false);
});

test("pendiente ya cobrada o cancelada: no se descuenta otra vez", () => {
  const estado = validado({ saldo: 2000, carreraActiva: { id: "s1", valor: 12000, primera: false, asignadaEn: ts(AHORA - HORA) } });
  const cobrada = revisarConductor({ estado, valor: 12000, ahora: AHORA,
    pendiente: { estado: "completado", cobrado: true, datos: { tarifa: { total: 12000 } } }, solicitudId: "s2" });
  assert.equal(cobrada.movimiento, null);
  assert.equal(cobrada.cambios.saldo, undefined);
  const cancelada = revisarConductor({ estado, valor: 12000, ahora: AHORA, pendiente: { estado: "cancelado" }, solicitudId: "s2" });
  assert.equal(cancelada.movimiento, null);
});

test("pendiente en revisión: se suelta sin cobrar y sigue para el ajuste (RF-13, RF-33)", () => {
  const activa = { id: "s1", valor: 12000, primera: false, asignadaEn: ts(AHORA - 80 * HORA), revisar: true };
  const estado = validado({ saldo: 2500, porRevisar: true, carreraActiva: activa });
  const pendiente = { estado: "completado", datos: { tarifa: { total: 12000 } } };
  // No se descuenta la comisión: con 2.500 alcanza para una de 12.000.
  const r = revisarConductor({ estado, valor: 12000, ahora: AHORA, pendiente, desde: AHORA - 100 * HORA, solicitudId: "s2" });
  assert.equal(r.movimiento.id, "revision_s1");
  assert.equal(r.movimiento.datos.monto, 0);
  assert.equal(r.movimiento.datos.revisar, true);
  assert.equal(r.movimiento.datos.saldoResultante, 2500);
  assert.equal(r.cambios.saldo ?? 2500, 2500);
  assert.equal(r.cambios.porRevisar, true);
  assert.equal(r.cambios.carreraActiva.id, "s2");
  assert.equal(r.primera, false);
});

test("primera en revisión: se gasta sin cobrar (RF-10); en curso sigue bloqueando (RF-56)", () => {
  const activa = { id: "s1", valor: 12000, primera: true, asignadaEn: ts(AHORA - 80 * HORA), revisar: true };
  const estado = validado({ saldo: 0, primeraCarreraUsada: null, porRevisar: true, carreraActiva: activa });
  const pendiente = { estado: "completado", datos: { tarifa: { total: 12000 } } };
  assert.equal(motivoDe(() => revisarConductor({ estado, valor: 12000, ahora: AHORA, pendiente,
    desde: AHORA - 100 * HORA, solicitudId: "s2" })).motivo, "saldo");
  const r = revisarConductor({ estado: { ...estado, saldo: 2000 }, valor: 12000, ahora: AHORA, pendiente,
    desde: AHORA - 100 * HORA, solicitudId: "s2" });
  assert.equal(r.movimiento.id, "revision_s1");
  assert.equal(r.movimiento.datos.tipo, "primera_carrera");
  assert.equal(r.cambios.primeraCarreraUsada, "s1");
  assert.equal(r.cambios.saldo ?? 2000, 2000);
  assert.equal(r.primera, false);

  assert.equal(motivoDe(() => revisarConductor({ estado, valor: 12000, ahora: AHORA,
    pendiente: { estado: "en ruta" }, solicitudId: "s2" })).motivo, "carrera_activa");
});

test("contraoferta retirada, rechazada o sin valor → no_disponible", () => {
  const oferta = (o) => abierta(12000, { contraofertas: { con: o } });
  assert.equal(motivoDe(() => ofertaVigente(abierta(12000), "con")).motivo, "no_disponible");
  assert.equal(motivoDe(() => ofertaVigente(oferta({ estado: "rechazada_cliente", valor: 8000 }), "con")).motivo, "no_disponible");
  assert.equal(motivoDe(() => ofertaVigente(oferta({ estado: "pendiente_cliente" }), "con")).motivo, "no_disponible");
  const ok = ofertaVigente(oferta({ estado: "pendiente_cliente", valor: 8000, conductor: { id: "con", nombre: "Ana" } }), "con");
  assert.equal(ok.valor, 8000);
  assert.equal(ok.conductor.nombre, "Ana");
});

const perfil = {
  nombre: " Ana ",
  apellido: "Díaz",
  foto: "https://usuarios/foto-propuesta.jpg",
  placa: "ABC123",
  modeloVehiculo: "Spark",
  colorVehiculo: "Rojo",
  fotoVehiculo: "https://usuarios/carro.jpg",
  calificacionPromedio: 4.8,
  totalCalificaciones: 12,
  pagos: { nequi: " 3001234567 ", banco: "", cuenta: "" },
  membresia: "activa",
};

test("copia del conductor: mismas claves que la app; en modo nuevo, la foto aprobada (002 RF-28)", () => {
  const nuevo = copiaConductor("con", perfil, { nuevo: true, estado: validado(), posicion: { lat: 8.2, lng: -73.3 } });
  assert.deepEqual(nuevo, {
    id: "con",
    nombre: "Ana Díaz",
    foto: "https://aprobada/foto.jpg",
    placa: "ABC123",
    modeloVehiculo: "Spark",
    colorVehiculo: "Rojo",
    lat: 8.2,
    lng: -73.3,
    fotoVehiculo: "https://usuarios/carro.jpg",
    calificacionPromedio: 4.8,
    totalCalificaciones: 12,
    pagos: { nequi: "3001234567", banco: "", cuenta: "" },
  });
  // Sin foto aprobada, ninguna: nunca la de `usuarios`.
  const sinFoto = copiaConductor("con", perfil, { nuevo: true, estado: validado({ fotoAprobadaUrl: null }) });
  assert.equal(sinFoto.foto, undefined);
  assert.equal(sinFoto.lat, undefined);
  // Antes del modo nuevo, como hoy: la de `usuarios`.
  assert.equal(copiaConductor("con", perfil, { nuevo: false }).foto, "https://usuarios/foto-propuesta.jpg");
  // Sin datos: textos vacíos y calificación 0.
  assert.deepEqual(copiaConductor("con", {}, { nuevo: false }), {
    id: "con", nombre: "", placa: "", modeloVehiculo: "", colorVehiculo: "",
    calificacionPromedio: 0, totalCalificaciones: 0,
  });
});

test("las cuentas del conductor no van en la oferta: entran al asignarlo, con el vehículo de su perfil", () => {
  const conductor = copiaConductor("con", perfil, { nuevo: false });
  assert.ok(conductor.pagos);
  const c = cambiosContraoferta("con", 8000, conductor);
  assert.equal(c.contraoferta.conductor.pagos, undefined);
  assert.equal(c.contraofertas.con.conductor.pagos, undefined);
  assert.equal(c.contraofertas.con.conductor.placa, "ABC123");
});

test("oferta con datos de otro: al aceptarla mandan el perfil y la foto que corresponde", () => {
  const falsa = {
    id: "otro", nombre: "Otra Persona", nombreCompleto: "Otra Persona", foto: "https://otra.jpg", fotoUrl: "x",
    placa: "XYZ999", foto_carro: "https://otra.jpg", calificacionPromedio: 5, totalCalificaciones: 900,
    pagos: { nequi: "1" }, lat: 8.2, lng: -73.3,
  };
  const posicion = { lat: 8.2, lng: -73.3 };
  for (const nuevo of [false, true]) {
    const datos = { nuevo, estado: validado(), perfil };
    assert.deepEqual(copiaDeOferta("con", falsa, datos), copiaConductor("con", perfil, { ...datos, posicion }));
  }
  // Sin promedio en el perfil, el de sus viajes; sin posición válida, ninguna.
  const copia = copiaDeOferta("con", { lat: "8", lng: null }, { nuevo: false, perfil: {}, calificacion: { promedio: 4, total: 3 } });
  assert.equal(copia.calificacionPromedio, 4);
  assert.equal(copia.lat, undefined);
  assert.equal(copiaDeOferta("con", null, { nuevo: false, perfil }).id, "con");
});

test("sin promedio en el perfil, el de sus viajes completados (como la app)", () => {
  const viajes = [
    { estado: "completado", calificacion: 5 },
    { estado: "Completado", calificacion: { score: 4 } },
    { estado: "completado", calificacion_cliente: "3" },
    { estado: "completado" }, // sin calificar
    { estado: "cancelado", calificacion: 1 },
  ];
  assert.deepEqual(calificacionDeViajes(viajes), { promedio: 4, total: 3 });
  assert.deepEqual(calificacionDeViajes([]), { promedio: 0, total: 0 });
  const copia = copiaConductor("con", {}, { nuevo: false, calificacion: calificacionDeViajes(viajes) });
  assert.equal(copia.calificacionPromedio, 4);
  assert.equal(copia.totalCalificaciones, 3);
  // Con promedio en el perfil manda el perfil.
  const conPerfil = copiaConductor("con", perfil, { nuevo: false, calificacion: { promedio: 1, total: 1 } });
  assert.equal(conPerfil.calificacionPromedio, 4.8);
});

test("escrituras en la solicitud: mismas claves que la app publicada", () => {
  const conductor = { id: "con" };
  assert.deepEqual(Object.keys(cambiosAceptar(conductor)).sort(), [
    "conductor", "contraoferta", "estado", "estadoContraoferta", "fecha de aceptacion conductor", "updatedAt",
  ].sort());
  assert.equal(cambiosAceptar(conductor).estado, "asignado");
  assert.equal(cambiosAceptar(conductor).estadoContraoferta, "sin_contraoferta");

  const c = cambiosContraoferta("con", 8000, conductor);
  assert.deepEqual(Object.keys(c).sort(), ["contraoferta", "contraofertas", "estado", "estadoContraoferta", "updatedAt"]);
  assert.equal(c.estado, "buscando");
  assert.equal(c.contraofertas.con.valor, 8000);
  assert.equal(c.contraofertas.con.estado, "pendiente_cliente");
  assert.deepEqual(Object.keys(c.contraofertas.con).sort(), ["conductor", "createdAt", "estado", "updatedAt", "valor"]);

  const a = cambiosAceptarContraoferta(8000, conductor);
  assert.deepEqual(Object.keys(a).sort(), [
    "conductor", "contraoferta", "contraofertas", "estado", "estadoContraoferta", "fechaAceptacionContraoferta",
    "tarifa", "updatedAt", "valorServicioPropuesto",
  ].sort());
  assert.equal(a.estadoContraoferta, "aceptada_cliente");
  assert.equal(a.tarifa.total, 8000);
  assert.equal(a.contraoferta.valor, 8000);
});
