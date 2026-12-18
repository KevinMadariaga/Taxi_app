// Penalización por cancelar con el pasajero a bordo.
//
// Regla de negocio: quien cancela con el viaje `en ruta`, sin un motivo exento,
// la primera vez solo queda avisado; la segunda debe el 10 % de su siguiente
// viaje y el conteo vuelve a empezar. Si debe el cliente, ese viaje le sale más
// caro; si debe el conductor, cobra menos. Siempre entre ellos dos: la app no
// recibe dinero.
//
// Todo vive en `penalizaciones/{uid}`, con una entrada por rol porque una
// misma cuenta puede ser cliente y conductor: la deuda en `{rol}`
// (`{solicitudId, motivo, creadaEn, aplicadaEn?}`) y el aviso en
// `avisos.{rol}` (1 = ya canceló una vez sin pagar). Solo lo escribe el
// servidor.
//
// Toda cancelación en ruta (con o sin motivo exento) marca el viaje con
// `canceladaEnRuta: true`, para que salga en el historial.

const PORCENTAJE = 10;

/** Los mismos textos que la app guarda en `cancelReason`
 * (`lib/domain/models/penalty.dart`). */
const MOTIVOS_EXENTOS = {
  cliente: ["No me siento seguro", "Problema con el vehículo"],
  conductor: [
    "No me siento seguro",
    "Problema con el vehículo",
    "El cliente pidió cancelar",
  ],
};

const ESTADOS_ACTIVOS = ["asignado", "en espera", "en camino", "en ruta"];

/**
 * Rol ('cliente' | 'conductor') que queda debiendo por esta cancelación, o
 * `null`. Sin `avisoPenalizacion` no se cobra: las versiones viejas de la app
 * dejan cancelar en ruta sin avisar.
 */
function rolPenalizado(estadoAnterior, estadoNuevo, data) {
  if (estadoAnterior !== "en ruta" || estadoNuevo !== "cancelado") return null;
  if (data.avisoPenalizacion !== true) return null;
  const rol = data.cancelledBy;
  if (rol !== "cliente" && rol !== "conductor") return null;
  return MOTIVOS_EXENTOS[rol].includes(data.cancelReason) ? null : rol;
}

/**
 * Ajuste para un viaje de [total], o `null` si nadie debe. Uno solo por viaje:
 * los dos juntos se anularían. `valor` es lo que se suma (negativo si el que
 * debe es el conductor), redondeado a $100.
 */
function calcularAjuste(total, { cliente, conductor }) {
  if (typeof total !== "number" || !(total > 0)) return null;
  const rol = cliente ? "cliente" : conductor ? "conductor" : null;
  if (!rol) return null;
  const monto = Math.round((total * PORCENTAJE) / 100 / 100) * 100;
  if (monto === 0) return null;
  return {
    rol,
    porcentaje: PORCENTAJE,
    valorOriginal: total,
    valor: rol === "cliente" ? monto : -monto,
  };
}

const refDe = (db, uid) => db.collection("penalizaciones").doc(uid);
const datos = (snap) => (snap.exists ? snap.data() : {});

/**
 * Cuenta la cancelación: la primera solo deja el aviso; con el aviso ya
 * puesto, anota la deuda y el conteo vuelve a cero. Una deuda por persona y
 * rol: si ya debe, no se acumula ni cuenta.
 */
async function anotarCancelacion(db, { uid, rol, solicitudId, motivo, ahora }) {
  await db.runTransaction(async (tx) => {
    const deudas = datos(await tx.get(refDe(db, uid)));
    if (deudas[rol]) return;
    const avisos = deudas.avisos || {};
    if (!avisos[rol]) {
      tx.set(refDe(db, uid), { ...deudas, avisos: { ...avisos, [rol]: 1 } });
      return;
    }
    tx.set(refDe(db, uid), {
      ...deudas,
      avisos: { ...avisos, [rol]: 0 },
      [rol]: { solicitudId, motivo: motivo || "", creadaEn: ahora },
    });
  });
}

/**
 * Ajusta el valor del viaje recién asignado si alguno de los dos debe. En
 * transacción y releyendo: repetir el evento no lo cobra dos veces, y un viaje
 * que ya se cerró no se toca.
 */
async function aplicarDeuda(db, { solicitudId, normalizar }) {
  const viajeRef = db.collection("solicitudes").doc(solicitudId);
  await db.runTransaction(async (tx) => {
    const viaje = datos(await tx.get(viajeRef));
    if (viaje.ajustePenalizacion) return;
    if (!ESTADOS_ACTIVOS.includes(normalizar(viaje.estado || ""))) return;
    const uids = {
      cliente: viaje.cliente && viaje.cliente.id,
      conductor: viaje.conductor && viaje.conductor.id,
    };
    const docs = {};
    for (const rol of ["cliente", "conductor"]) {
      docs[rol] = uids[rol] ? datos(await tx.get(refDe(db, uids[rol]))) : {};
    }
    // Ya se está cobrando en otro viaje suyo.
    const debe = (rol) => {
      const deuda = docs[rol][rol];
      return !!deuda && (!deuda.aplicadaEn || deuda.aplicadaEn === solicitudId);
    };
    const ajuste = calcularAjuste(viaje.tarifa && viaje.tarifa.total, {
      cliente: debe("cliente"),
      conductor: debe("conductor"),
    });
    if (!ajuste) return;
    const { rol } = ajuste;
    tx.update(viajeRef, {
      "tarifa.total": ajuste.valorOriginal + ajuste.valor,
      ajustePenalizacion: ajuste,
    });
    tx.set(refDe(db, uids[rol]), {
      ...docs[rol],
      [rol]: { ...docs[rol][rol], aplicadaEn: solicitudId },
    });
  });
}

/** Cerró el viaje que la cobraba: pagada si se completó; si no, queda libre
 * para el siguiente. */
async function cerrarDeuda(db, { uid, rol, solicitudId, pagada }) {
  await db.runTransaction(async (tx) => {
    const deudas = datos(await tx.get(refDe(db, uid)));
    if (!deudas[rol] || deudas[rol].aplicadaEn !== solicitudId) return;
    const { [rol]: deuda, ...resto } = deudas;
    if (!pagada) {
      const { aplicadaEn, ...pendiente } = deuda;
      resto[rol] = pendiente;
    }
    tx.set(refDe(db, uid), resto);
  });
}

/**
 * Todo lo que hace un cambio de estado con las penalizaciones. [unaVez] evita
 * que un evento repetido vuelva a anotar una deuda ya pagada.
 */
async function procesarPenalizacion(
  db,
  { solicitudId, estadoAnterior, estadoNuevo, data, normalizar, unaVez, ahora }
) {
  if (estadoNuevo === "asignado") {
    await aplicarDeuda(db, { solicitudId, normalizar });
    return;
  }
  const uidDe = (rol) => data[rol] && data[rol].id;
  const cerrado = ["completado", "cancelado", "sin respuesta"].includes(estadoNuevo);
  const ajuste = data.ajustePenalizacion;
  if (cerrado && ajuste && uidDe(ajuste.rol)) {
    await cerrarDeuda(db, {
      uid: uidDe(ajuste.rol),
      rol: ajuste.rol,
      solicitudId,
      pagada: estadoNuevo === "completado",
    });
  }
  const rol = rolPenalizado(estadoAnterior, estadoNuevo, data);
  if (rol && uidDe(rol) && (await unaVez())) {
    await anotarCancelacion(db, {
      uid: uidDe(rol),
      rol,
      solicitudId,
      motivo: data.cancelReason,
      ahora,
    });
  }
  // Al final: si falla, el cobro ya quedó anotado.
  if (estadoAnterior === "en ruta" && estadoNuevo === "cancelado") {
    // No cambia el estado: no vuelve a disparar este trigger.
    const viajeRef = db.collection("solicitudes").doc(solicitudId);
    await db.runTransaction(async (tx) => tx.update(viajeRef, { canceladaEnRuta: true }));
  }
}

/** Una cancelada en ruta no se purga: sale en el historial. */
const seConservaCancelada = (data) => data.canceladaEnRuta === true;

module.exports = {
  seConservaCancelada,
  PORCENTAJE,
  MOTIVOS_EXENTOS,
  rolPenalizado,
  calcularAjuste,
  procesarPenalizacion,
};
