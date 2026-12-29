// Asignar conductor desde el servidor (spec 001 RF-2, RF-17 a RF-19, RF-37,
// RF-55, RF-56, RF-63, RF-68; spec 002 RF-3, RF-28).
//
// Las tres funciones invocables (`aceptarSolicitud`, `enviarContraoferta`,
// `aceptarContraoferta`) llaman a `aceptar`, `contraofertar` y
// `aceptarOferta`, que hacen una transacción con el Admin SDK. La condición
// es la de `condicion_conductor.js` y el cobro pendiente, el de
// `comisiones.js`: aquí solo se arman las lecturas y las escrituras.
//
// Antes del modo nuevo (fase previa, D-14) la membresía ya no cuenta: se
// revisa lo mismo que en modo nuevo salvo el saldo, y además, por si falta
// la copia en `conductores_estado`, `usuarios.deshabilitado` y la pausa de
// `sanciones_conductores`. En `solicitudes` se escriben las mismas claves que
// la app (`driver_request_firestore_service.dart` y
// `trip_request_firestore_service.dart`), para que las versiones viejas las lean.
//
// Concurrencia (CA-34): en las dos fases toda asignación lee y escribe
// `conductores_estado/{uid}` en su transacción (en la fase previa,
// `carreraActiva` con `previa: true`, D-16), así que dos aceptaciones del
// mismo conductor no pueden terminar las dos: la segunda ve `carreraActiva`.

const { HttpsError } = require("firebase-functions/v2/https");
const { FieldValue } = require("firebase-admin/firestore");
const { ms, desde, modoNuevo, valorPactado, puedeAceptar, identidadDe } = require("./condicion_conductor");
const { calcularCobro, liberarEnRevision, ajuste, cerrarRevision } = require("./comisiones");
const { fotoDePerfil } = require("./identidad");

const ACTIVOS = ["asignado", "en espera", "en camino", "en ruta"];

const MENSAJES = {
  no_disponible: "La solicitud ya no está disponible.",
  valor_cambio: "El valor de la solicitud cambió.",
  saldo: "Abona a tus comisiones para aceptar nuevas solicitudes",
  no_habilitado: "Todavía no puedes aceptar solicitudes.",
  carrera_activa: "Ya tienes una carrera activa.",
  identidad: "Valida tu identidad para aceptar solicitudes",
  tarjeta: "Sube la tarjeta de propiedad de tu vehículo para aceptar solicitudes",
};

function rechazo(motivo, extra = {}) {
  return new HttpsError("failed-precondition", MENSAJES[motivo], { motivo, ...extra });
}

/** Igual que `SolicitudEstado.normalize` de la app. */
function normalizarEstado(raw) {
  const s = String(raw ?? "").toLowerCase().trim().replace(/[_-]/g, " ");
  if (!s) return s;
  if (s.includes("en ruta") || s.includes("enruta")) return "en ruta";
  if (s.includes("en camino") || s.includes("encam")) return "en camino";
  if (s.includes("en espera") || s.includes("enespera")) return "en espera";
  if (s.includes("asignado") || s.includes("assigned")) return "asignado";
  if (s.includes("buscand") || s === "pending" || s === "pendiente") return "buscando";
  if (s.includes("cancel") || s.includes("anulad")) return "cancelado";
  if (["sin respuesta", "sinrespuesta", "no responde", "no response"].some((v) => s.includes(v))) return "sin respuesta";
  if (s.includes("complet") || s.includes("finaliz")) return "completado";
  return s;
}

const estadoDe = (solicitud) => normalizarEstado(solicitud && (solicitud.estado ?? solicitud.status));

/** Solo una solicitud en búsqueda recibe conductor (RF-37). */
function revisarAbierta(solicitud) {
  if (estadoDe(solicitud) !== "buscando") throw rechazo("no_disponible");
}

/** RF-55: devuelve el valor actual si es el que vio el conductor. */
function revisarValor(solicitud, valorVisto) {
  const actual = valorPactado(solicitud) ?? 0;
  if (valorVisto == null || Number(valorVisto) !== actual) throw rechazo("valor_cambio", { valorNuevo: actual });
  return actual;
}

/**
 * Fase previa: deshabilitado en `usuarios` o en pausa en
 * `sanciones_conductores`, por si la copia de `conductores_estado` aún no
 * llegó (D-14, D-17). La membresía ya no cuenta.
 */
function revisarHabilitado(perfil, sancion, ahora) {
  if (perfil && perfil.deshabilitado === true) throw rechazo("no_habilitado");
  const pausa = ms(sancion && sancion.bloqueadoHasta);
  if (pausa != null && pausa > ahora) throw rechazo("no_habilitado");
}

/**
 * ¿Puede quedar con esta carrera de [valor]? Si no, lanza el
 * motivo. Si sí, devuelve los cambios de `conductores_estado/{uid}`: la
 * carrera nueva en `carreraActiva` (fecha del servidor, RF-63) y, si la
 * anterior está completada sin cobrar, su cobro (RF-68, D-5). Si esa está
 * en revisión, se suelta sin cobrar (`liberarEnRevision`).
 *
 * `pendiente`: la solicitud de `estado.carreraActiva` (`estado` normalizado o
 * null si no existe, `datos`, `cobrado` si su movimiento ya existe).
 * `otraActiva`: hay otra solicitud activa con su `conductor.id` (asignada
 * antes del modo nuevo, sin `carreraActiva`).
 * `previa`: fase previa (D-14, D-16): sin saldo, y la carrera queda con
 * `previa: true` y `primera: false` (no gasta la primera ni se cobra).
 * `config` y `perfil`: `config/comision` y `usuarios/{uid}` del `getAll`
 * inicial, para la exigencia de tarjeta y la placa del momento (004 D-21).
 */
function revisarConductor({
  estado, valor, ahora, pendiente = null, otraActiva = false, desde: inicio = null, solicitudId, previa = false,
  config = null, perfil = null,
}) {
  const estadoPendiente = pendiente && !pendiente.cobrado ? pendiente.estado : null;
  // Completada y en revisión: se decide como ya soltada, sin su comisión.
  const liberada = estadoPendiente === "completado" && estado.carreraActiva.revisar
    ? liberarEnRevision(estado, { id: estado.carreraActiva.id, ...pendiente.datos }, { desde: inicio })
    : null;
  const r = liberada
    ? puedeAceptar({ ...estado, ...liberada.cambios }, valor, ahora, { config, perfil })
    : puedeAceptar(estado, valor, ahora, { estadoCarreraActiva: estadoPendiente, previa, config, perfil });
  if (!r.ok) {
    const extra = r.motivo === "saldo" ? { saldoExigido: r.saldoExigido }
      : r.motivo === "identidad" ? { identidad: identidadDe(estado) } : {};
    throw rechazo(r.motivo, extra);
  }
  if (otraActiva) throw rechazo("carrera_activa");

  let movimiento = liberada ? liberada.movimiento : null;
  let cambios = liberada ? liberada.cambios : {};
  if (estadoPendiente === "completado" && !liberada) {
    // Sin valor legible cobra $0 y deja `porRevisar` (no bloquea al conductor).
    const cobro = calcularCobro(estado, { id: estado.carreraActiva.id, ...pendiente.datos }, { desde: inicio });
    if (cobro) {
      movimiento = { id: cobro.id, datos: cobro.movimiento };
      cambios = cobro.cambios;
    }
  }
  const primera = !previa && !(cambios.primeraCarreraUsada ?? estado.primeraCarreraUsada);
  return {
    primera,
    movimiento,
    cambios: {
      ...cambios,
      carreraActiva: {
        id: solicitudId,
        valor,
        primera,
        ...(previa ? { previa: true } : {}),
        asignadaEn: FieldValue.serverTimestamp(),
        fallos: 0,
      },
    },
  };
}

/** Contraoferta vigente de [conductorId] (la que acepta el cliente). */
function ofertaVigente(solicitud, conductorId) {
  const ofertas = solicitud && solicitud.contraofertas;
  const oferta = ofertas && typeof ofertas === "object" ? ofertas[conductorId] : null;
  const valor = Number(oferta && oferta.valor);
  if (!oferta || oferta.estado !== "pendiente_cliente" || oferta.valor == null || !Number.isFinite(valor)) {
    throw rechazo("no_disponible");
  }
  return { valor, conductor: oferta.conductor };
}

const texto = (...valores) => {
  for (const v of valores) {
    const t = String(v ?? "").trim();
    if (t) return t;
  }
  return null;
};
const numero = (v) => (typeof v === "number" ? v : v == null || v === "" ? NaN : Number(v));

/** Igual que `resolverCalificacionConductor` con el perfil (sin viajes). */
function calificacion(p) {
  const total = Math.trunc(numero(p.totalCalificaciones ?? p.ratingCount ?? p.totalRatings));
  const promedio = numero(p.calificacionConductor ?? p.calificacionPromedio ?? p.ratingPromedio ?? p.rating);
  return total > 0 && Number.isFinite(promedio)
    ? { promedio: Math.min(5, Math.max(0, promedio)), total }
    : { promedio: 0, total: 0 };
}

/**
 * Promedio de los viajes completados de un conductor, igual que
 * `ratingFromTrips` de la app: para quien fue calificado antes de que el
 * servidor consolidara el promedio en `usuarios`.
 */
function calificacionDeViajes(viajes) {
  let suma = 0;
  let total = 0;
  for (const v of viajes) {
    if (estadoDe(v) !== "completado") continue;
    const crudo = v.calificacion ?? v.calificacion_cliente;
    const puntaje = numero(crudo && typeof crudo === "object" ? crudo.score ?? crudo.puntaje ?? crudo.valor : crudo);
    if (!Number.isFinite(puntaje)) continue;
    suma += puntaje;
    total++;
  }
  return total > 0 ? { promedio: suma / total, total } : { promedio: 0, total: 0 };
}

/**
 * Sin promedio en [perfil], lee sus viajes (consulta sin transacción). Una
 * sola vez por llamada: si la transacción se reintenta, reusa el resultado.
 * No se filtra por `estado` en la consulta: `calificacionDeViajes` también
 * cuenta `status` y variantes como "finalizado".
 */
function calificacionUnaVez(db, uid) {
  let cal;
  return async (perfil) => {
    if (cal !== undefined) return cal;
    if (calificacion(perfil || {}).total > 0) return (cal = null);
    const snap = await db.collection("solicitudes").where("conductor.id", "==", uid).get();
    return (cal = calificacionDeViajes(snap.docs.map((d) => d.data())));
  };
}

/** Vehículo del perfil: el que se compara con la tarjeta aprobada al aceptar. */
function vehiculoDe(p) {
  const fotoVehiculo = texto(p.fotoVehiculo, p.vehiclePhotoUrl);
  return {
    placa: texto(p.placa) ?? "",
    modeloVehiculo: texto(p.modeloVehiculo) ?? "",
    colorVehiculo: texto(p.colorVehiculo) ?? "",
    ...(fotoVehiculo ? { fotoVehiculo } : {}),
  };
}

/** Cuentas para pagarle, si registró alguna. */
function pagosDe(p) {
  if (!p.pagos || typeof p.pagos !== "object") return {};
  const pagos = { nequi: texto(p.pagos.nequi) ?? "", banco: texto(p.pagos.banco) ?? "", cuenta: texto(p.pagos.cuenta) ?? "" };
  return pagos.nequi || pagos.cuenta ? { pagos } : {};
}

/**
 * Copia del conductor que queda en la solicitud (`_driverPayload` de la app).
 * [calificacion]: la de sus viajes, si el perfil no tiene promedio.
 * En modo nuevo la foto es la aprobada (`conductores_estado.fotoAprobadaUrl`),
 * nunca la de `usuarios` (002 RF-28).
 */
function copiaConductor(uid, perfil, { nuevo, estado, posicion, calificacion: deViajes = null } = {}) {
  const p = perfil || {};
  const nombre = texto(p.nombre);
  const foto = nuevo ? texto(estado && estado.fotoAprobadaUrl) : fotoDePerfil(p);
  const delPerfil = calificacion(p);
  const { promedio, total } = delPerfil.total > 0 || !deViajes ? delPerfil : deViajes;
  return {
    id: uid,
    nombre: nombre ? [nombre, texto(p.apellido)].filter(Boolean).join(" ") : "",
    ...(foto ? { foto } : {}),
    ...vehiculoDe(p),
    ...(posicion ? { lat: posicion.lat, lng: posicion.lng } : {}),
    calificacionPromedio: promedio,
    totalCalificaciones: total,
    ...pagosDe(p),
  };
}

/**
 * Copia del conductor de una oferta aceptada. De la oferta solo sale la
 * posición: antes de la entrada en vigor la escribe la app y podría traer el
 * nombre, la foto o la calificación de otro.
 */
function copiaDeOferta(uid, oferta, { nuevo, estado, perfil, calificacion: cal } = {}) {
  const { lat, lng } = oferta && typeof oferta === "object" ? oferta : {};
  const posicion = Number.isFinite(lat) && Number.isFinite(lng) ? { lat, lng } : null;
  return copiaConductor(uid, perfil, { nuevo, estado, posicion, calificacion: cal });
}

/** `accept` de la app del conductor. */
function cambiosAceptar(conductor) {
  return {
    estado: "asignado",
    conductor,
    estadoContraoferta: "sin_contraoferta",
    contraoferta: { estado: "sin_contraoferta", updatedAt: FieldValue.serverTimestamp() },
    "fecha de aceptacion conductor": FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  };
}

/**
 * `sendCounteroffer` de la app del conductor (se escribe con merge). Sin sus
 * cuentas: la solicitud sigue abierta y la leen otros conductores.
 */
function cambiosContraoferta(uid, valor, { pagos: _, ...conductor }) {
  const oferta = {
    estado: "pendiente_cliente",
    valor,
    conductor,
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  };
  return {
    estado: "buscando",
    estadoContraoferta: "pendiente_cliente",
    updatedAt: FieldValue.serverTimestamp(),
    contraoferta: oferta, // campo único legacy, para versiones viejas
    contraofertas: { [uid]: oferta },
  };
}

/** `acceptOffer` de la app del cliente (se escribe con merge). */
function cambiosAceptarContraoferta(valor, conductor) {
  return {
    estado: "asignado",
    conductor,
    valorServicioPropuesto: valor,
    estadoContraoferta: "aceptada_cliente",
    updatedAt: FieldValue.serverTimestamp(),
    fechaAceptacionContraoferta: FieldValue.serverTimestamp(),
    tarifa: { total: valor, propuestaCliente: valor, updatedAt: FieldValue.serverTimestamp() },
    contraoferta: {
      estado: "aceptada_cliente",
      valor,
      conductor,
      respondedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    contraofertas: FieldValue.delete(),
  };
}

// ---------------------------------------------------------------------------
// Transacciones (Admin SDK). Todas las lecturas van antes de las escrituras.
// ---------------------------------------------------------------------------

function idDe(v, campo) {
  const t = typeof v === "string" ? v.trim() : "";
  if (!t || t.includes("/")) throw new HttpsError("invalid-argument", `Falta ${campo}.`);
  return t;
}

function posicionDe(p) {
  return p && Number.isFinite(p.lat) && Number.isFinite(p.lng) ? { lat: p.lat, lng: p.lng } : null;
}

const estadoRefDe = (db, uid) => db.collection("conductores_estado").doc(uid);

/**
 * Con [estado] (`conductores_estado/{uid}`, leído en el `getAll` inicial),
 * lee lo demás que decide si [uid] puede quedar con una carrera: la
 * solicitud de su `carreraActiva` (y si ya se cobró) y si tiene otra activa.
 * Las dos lecturas van en paralelo.
 */
async function leerConductor(tx, db, uid, solicitudId, estado) {
  const estadoRef = estadoRefDe(db, uid);
  const activaId = estado && estado.carreraActiva && estado.carreraActiva.id;
  const [pendiente, activas] = await Promise.all([
    activaId
      ? tx.getAll(
        db.collection("solicitudes").doc(activaId),
        estadoRef.collection("movimientos").doc(`comision_${activaId}`),
      ).then(([snap, mov]) => ({ estado: snap.exists ? estadoDe(snap.data()) : null, datos: snap.data() || {}, cobrado: mov.exists }))
      : null,
    tx.get(db.collection("solicitudes")
      .where("conductor.id", "==", uid)
      .where("estado", "in", ACTIVOS)),
  ]);
  const otraActiva = activas.docs.some((d) => d.id !== solicitudId && d.id !== activaId);
  return { estadoRef, estado, pendiente, otraActiva };
}

/** Al quedar asignado: su estado, el cobro pendiente y su presencia. */
function escribirAsignacion(tx, estadoRef, r) {
  if (r.movimiento) {
    tx.set(estadoRef.collection("movimientos").doc(r.movimiento.id),
      { ...r.movimiento.datos, creadoEn: FieldValue.serverTimestamp() });
  }
  tx.update(estadoRef, r.cambios);
  // Con su app cerrada nadie más la borra y seguiría saliendo disponible.
  tx.delete(estadoRef.firestore.collection("conductores_conectados").doc(estadoRef.id));
}

/** `aceptarSolicitud`: el conductor [uid] se asigna al valor que vio. */
async function aceptar(db, uid, datos, ahora = Date.now()) {
  const solicitudId = idDe(datos && datos.solicitudId, "la solicitud");
  const posicion = posicionDe(datos && datos.posicion);
  const ref = db.collection("solicitudes").doc(solicitudId);
  const calificacionDe = calificacionUnaVez(db, uid);
  return db.runTransaction(async (tx) => {
    const [configSnap, solSnap, perfilSnap, sancionSnap, estadoSnap] = await tx.getAll(
      db.collection("config").doc("comision"),
      ref,
      db.collection("usuarios").doc(uid),
      db.collection("sanciones_conductores").doc(uid),
      estadoRefDe(db, uid),
    );
    const config = configSnap.data();
    const solicitud = solSnap.data();
    const perfil = perfilSnap.data() || {};
    const nuevo = modoNuevo(config, uid, ahora);

    revisarAbierta(solicitud);
    const valor = revisarValor(solicitud, datos.valorVisto);
    const { estadoRef, estado, pendiente, otraActiva } = await leerConductor(tx, db, uid, solicitudId, estadoSnap.data());
    const r = revisarConductor({
      estado, valor, ahora, pendiente, otraActiva, desde: desde(config, uid), solicitudId, previa: !nuevo, config, perfil,
    });
    if (!nuevo) revisarHabilitado(perfil, sancionSnap.data(), ahora);
    const cal = await calificacionDe(perfil);
    tx.update(ref, cambiosAceptar(copiaConductor(uid, perfil, { nuevo, estado, posicion, calificacion: cal })));
    escribirAsignacion(tx, estadoRef, r);
    return { primera: r.primera };
  });
}

/** `enviarContraoferta`: el conductor [uid] propone [datos.valor]. */
async function contraofertar(db, uid, datos, ahora = Date.now()) {
  const solicitudId = idDe(datos && datos.solicitudId, "la solicitud");
  const valor = Number(datos && datos.valor);
  if (!Number.isFinite(valor) || valor <= 0) throw new HttpsError("invalid-argument", "Valor inválido.");
  const posicion = posicionDe(datos.posicion);
  const ref = db.collection("solicitudes").doc(solicitudId);
  const calificacionDe = calificacionUnaVez(db, uid);
  return db.runTransaction(async (tx) => {
    const [configSnap, solSnap, perfilSnap, sancionSnap, estadoSnap] = await tx.getAll(
      db.collection("config").doc("comision"),
      ref,
      db.collection("usuarios").doc(uid),
      db.collection("sanciones_conductores").doc(uid),
      estadoRefDe(db, uid),
    );
    const config = configSnap.data();
    const nuevo = modoNuevo(config, uid, ahora);
    revisarAbierta(solSnap.data());
    const leido = await leerConductor(tx, db, uid, solicitudId, estadoSnap.data());
    const { estado } = leido;
    // Solo decide: el cobro pendiente se liquida al quedar asignado.
    revisarConductor({
      ...leido, valor, ahora, desde: desde(config, uid), solicitudId, previa: !nuevo, config, perfil: perfilSnap.data(),
    });
    if (!nuevo) revisarHabilitado(perfilSnap.data(), sancionSnap.data(), ahora);
    const cal = await calificacionDe(perfilSnap.data());
    const conductor = copiaConductor(uid, perfilSnap.data(), { nuevo, estado, posicion, calificacion: cal });
    tx.set(ref, cambiosContraoferta(uid, valor, conductor), { merge: true });
    return { ok: true };
  });
}

/** `aceptarContraoferta`: el cliente [uid] acepta la oferta de [datos.conductorId]. */
async function aceptarOferta(db, uid, datos, ahora = Date.now()) {
  const solicitudId = idDe(datos && datos.solicitudId, "la solicitud");
  const conductorId = idDe(datos && datos.conductorId, "el conductor");
  const ref = db.collection("solicitudes").doc(solicitudId);
  const calificacionDe = calificacionUnaVez(db, conductorId);
  return db.runTransaction(async (tx) => {
    const [configSnap, solSnap, perfilSnap, sancionSnap, estadoSnap] = await tx.getAll(
      db.collection("config").doc("comision"),
      ref,
      db.collection("usuarios").doc(conductorId),
      db.collection("sanciones_conductores").doc(conductorId),
      estadoRefDe(db, conductorId),
    );
    const solicitud = solSnap.data();
    if (solicitud && (solicitud.cliente || {}).id !== uid) {
      throw new HttpsError("permission-denied", "La solicitud no es tuya.");
    }
    revisarAbierta(solicitud);
    const { valor, conductor } = ofertaVigente(solicitud, conductorId);
    const config = configSnap.data();

    // Al cliente no se le dice por qué (saldo, pausa…): solo que ese
    // conductor ya no está disponible, y su búsqueda sigue abierta.
    const noDisponible = (e) => {
      if (e instanceof HttpsError && e.code === "failed-precondition") throw rechazo("no_disponible");
      throw e;
    };

    const nuevo = modoNuevo(config, conductorId, ahora);

    const leido = await leerConductor(tx, db, conductorId, solicitudId, estadoSnap.data());
    let r;
    try {
      r = revisarConductor({
        ...leido, valor, ahora, desde: desde(config, conductorId), solicitudId, previa: !nuevo, config, perfil: perfilSnap.data(),
      });
      if (!nuevo) revisarHabilitado(perfilSnap.data(), sancionSnap.data(), ahora);
    } catch (e) {
      noDisponible(e);
    }
    const perfil = perfilSnap.data();
    const copia = copiaDeOferta(conductorId, conductor, {
      nuevo, estado: leido.estado, perfil, calificacion: await calificacionDe(perfil),
    });
    tx.set(ref, cambiosAceptarContraoferta(valor, copia), { merge: true });
    escribirAsignacion(tx, leido.estadoRef, r);
    return { ok: true };
  });
}

/**
 * `ajustarSaldo` del administrador [uid] (RF-33). Con `resolverRevision`,
 * además cierra la revisión (`cerrarRevision`): para eso lee la carrera de
 * `carreraActiva` si está en revisión. [datos.ajusteId] (las versiones viejas
 * no lo mandan) identifica el intento: si se perdió la respuesta y lo repite,
 * no se aplica dos veces.
 */
async function ajustarSaldo(db, uid, datos) {
  const conductorId = idDe(datos && datos.conductorId, "el conductor");
  const resolver = datos.resolverRevision === true;
  const estadoRef = estadoRefDe(db, conductorId);
  const movimientos = estadoRef.collection("movimientos");
  const movRef = datos.ajusteId == null ? movimientos.doc() : movimientos.doc(`ajuste_${idDe(datos.ajusteId, "el ajuste")}`);
  return db.runTransaction(async (tx) => {
    const [perfil, estadoSnap] = await tx.getAll(db.collection("usuarios").doc(uid), estadoRef);
    const estado = estadoSnap.data();
    let r;
    try {
      r = ajuste(estado, Number(datos.monto), datos.motivo, perfil.data(), resolver);
    } catch (e) {
      throw new HttpsError(e.code || "invalid-argument", e.message);
    }
    const previo = await tx.get(movRef);
    if (previo.exists) {
      return { saldo: previo.get("saldoResultante"), monto: previo.get("monto"), repetido: true };
    }
    const activa = estado && estado.carreraActiva;
    let estadoCarrera = null;
    if (resolver && activa && activa.revisar && activa.id) {
      const snap = await tx.get(db.collection("solicitudes").doc(activa.id));
      estadoCarrera = snap.exists ? estadoDe(snap.data()) : null;
    }
    tx.create(movRef, {
      ...r.movimiento,
      por: uid,
      creadoEn: FieldValue.serverTimestamp(),
    });
    tx.set(estadoRef, { saldo: r.saldo, ...(resolver ? cerrarRevision(estado, estadoCarrera) : {}) }, { merge: true });
    return { saldo: r.saldo, monto: r.movimiento.monto };
  });
}

module.exports = {
  MENSAJES,
  idDe,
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
  aceptar,
  contraofertar,
  aceptarOferta,
  ajustarSaldo,
};
