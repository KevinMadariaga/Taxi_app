// Cambios del saldo del conductor (spec 001 RF-4 a RF-12, RF-21, RF-33, RF-44)
// y quién sale del reparto y de la presencia (RF-16, RF-65, RF-66).
//
// Solo calcula: quien llama escribe, en la misma transacción, el movimiento
// con el id que se devuelve y los cambios de `conductores_estado/{uid}`. Crear
// `movimientos/comision_{solicitudId}` o `recarga_{referencia}` es a la vez la
// marca de cobrada o acreditada (RF-9, RF-26): si ya existe, no se aplica.

const { ms, saldoDe, fallo, modoNuevo, puedeRecibir, valorPactado, comision } = require("./condicion_conductor");
const { rolDe } = require("./usuarios");

const PORCENTAJE = 10;

/**
 * Cobro de la carrera completada [solicitud] (`{id, ...datos}`), o `null` si
 * no se cobra ni gasta la primera: asignada antes de [desde] o sin fecha de
 * asignación del servidor (`carreraActiva.asignadaEn`), que se trata como
 * anterior (RF-44). Tampoco una de la fase previa (`carreraActiva.previa`,
 * D-16), aunque el reloj del servidor la ponga después de [desde].
 * Solo para carreras completadas (RF-11).
 * La primera carrera queda registrada con $0 (RF-10); la gratis de un cliente
 * no paga comisión (RF-12). Si la comisión supera el saldo, Ride asume la
 * diferencia y el saldo queda en $0 (RF-21).
 */
function calcularCobro(estado, solicitud, { desde, gratis = false }) {
  const activa = estado && estado.carreraActiva;
  const asignadaEn = activa && activa.id === solicitud.id && !activa.previa ? ms(activa.asignadaEn) : null;
  if (desde == null || asignadaEn == null || asignadaEn < desde) return null;

  // Valor $0, ausente o ilegible: comisión $0 y queda para revisión (casos
  // límite de la spec). No bloquea al conductor; lo corrige un ajuste (RF-33).
  const valor = valorPactado(solicitud);
  const revisar = valor == null;

  const saldo = saldoDe(estado);
  const primera = !estado.primeraCarreraUsada;
  const debida = primera || gratis || revisar ? 0 : comision(valor);
  const cobrada = Math.min(debida, saldo);
  const saldoNuevo = saldo - cobrada;

  return {
    id: `comision_${solicitud.id}`,
    movimiento: {
      tipo: primera ? "primera_carrera" : "comision",
      monto: 0 - cobrada, // no -0
      saldoResultante: saldoNuevo,
      solicitudId: solicitud.id,
      valorCarrera: valor,
      porcentaje: PORCENTAJE,
      asumidoPorRide: debida - cobrada,
      ...(revisar ? { revisar: true } : {}),
    },
    cambios: {
      saldo: saldoNuevo,
      ...(primera ? { primeraCarreraUsada: solicitud.id } : {}),
      carreraActiva: null,
      ...(revisar ? { porRevisar: true } : {}),
    },
  };
}

const SUELTA = Object.freeze({ movimiento: null, cambios: { carreraActiva: null } });

/**
 * Qué hacer con `carreraActiva` cuando su carrera [solicitud] (`{id, ...}`)
 * cambia: `null` si no hay nada que hacer (no es su carrera activa o sigue en
 * curso); si no, `{movimiento: {id, datos} | null, cambios}` para escribir en
 * la misma transacción. `estadoSolicitud`: normalizado, null si ya no existe.
 * `cobrado`: `movimientos/comision_{id}` ya existe (RF-9: solo se suelta).
 * Cancelada o sin respuesta: se suelta sin cobrar ni gastar la primera (RF-11).
 */
function liquidar(estado, solicitud, { estadoSolicitud, cobrado, desde, gratis = false }) {
  const activa = estado && estado.carreraActiva;
  if (!activa || activa.id !== solicitud.id) return null;
  if (cobrado || ["cancelado", "sin respuesta", null].includes(estadoSolicitud)) return SUELTA;
  if (estadoSolicitud !== "completado") return null;
  // En revisión no se cobra sola: el ajuste del administrador decide (RF-13, RF-33).
  if (activa.revisar) return null;
  // ponytail: RF-67 (carrera gratis de la 003) entra aquí con `gratis`.
  const cobro = calcularCobro(estado, solicitud, { desde, gratis });
  if (!cobro) return SUELTA; // asignada antes de la entrada en vigor (RF-44)
  return { movimiento: { id: cobro.id, datos: cobro.movimiento }, cambios: cobro.cambios };
}

/**
 * Carrera completada que quedó en revisión (`carreraActiva.revisar`, RF-13)
 * cuando el conductor acepta otra: se suelta sin cobrar, porque el
 * administrador puede haberla corregido ya con un ajuste (otro movimiento, no
 * `comision_{id}`, así que RF-9 no evitaría el doble cobro). Deja un
 * registro de $0 (`revision_{id}`) y `porRevisar`: decide el ajuste (RF-33).
 * Si era su primera, se gasta (RF-10): no mueve el saldo. Misma forma que
 * `liquidar`.
 */
function liberarEnRevision(estado, solicitud, { desde }) {
  const cobro = calcularCobro(estado, solicitud, { desde, gratis: true });
  if (!cobro) return SUELTA; // asignada antes de la entrada en vigor (RF-44)
  // La marca de revisión la pone la tarea de 72 h junto con `porRevisar`:
  // en `false`, ya la resolvió un ajuste y no se vuelve a abrir.
  if (estado.porRevisar === false) {
    const { porRevisar, ...cambios } = cobro.cambios;
    return { movimiento: null, cambios };
  }
  return {
    movimiento: { id: `revision_${solicitud.id}`, datos: { ...cobro.movimiento, revisar: true } },
    cambios: { ...cobro.cambios, porRevisar: true },
  };
}

/**
 * Cambios de `conductores_estado` al resolver la revisión con un ajuste
 * (RF-33). Si `carreraActiva` es la carrera en revisión y ya terminó
 * ([estadoCarrera] normalizado = completado), se suelta como en
 * `liberarEnRevision`, gastando la primera si lo era (RF-10): si no, la
 * siguiente aceptación volvía a abrir la revisión ya resuelta.
 */
function cerrarRevision(estado, estadoCarrera) {
  const activa = estado && estado.carreraActiva;
  if (!activa || !activa.revisar || estadoCarrera !== "completado") return { porRevisar: false };
  return {
    porRevisar: false,
    carreraActiva: null,
    ...(!estado.primeraCarreraUsada ? { primeraCarreraUsada: activa.id } : {}),
  };
}

/** Saldo nuevo y movimientos de una recarga aprobada (el bono, aparte). */
function acreditarRecarga(estado, { referencia, saldo: recarga, bono = 0 }) {
  let saldo = saldoDe(estado);
  const movimientos = [];
  for (const [tipo, monto] of [["recarga", recarga], ["bono", bono]]) {
    if (!(monto > 0)) continue;
    saldo += monto;
    movimientos.push({ id: `${tipo}_${referencia}`, tipo, monto, saldoResultante: saldo, referencia });
  }
  return { saldo, movimientos };
}

/**
 * Ajuste del administrador (RF-33). [perfil]: `usuarios/{uid}` de quien lo
 * pide; solo `rol`, como `isAdminRole()` (`role` lo escribe el usuario).
 * El saldo no baja de $0; el movimiento registra lo que de verdad cambió,
 * para que la suma siga dando el saldo. $0 solo con [resolverRevision]: cierra
 * la revisión sin cobrar (queda el movimiento con el motivo).
 */
function ajuste(estado, monto, motivo, perfil, resolverRevision = false) {
  if (!["admin", "administrador"].includes(rolDe({ rol: perfil && perfil.rol }))) {
    throw fallo("permission-denied", "Solo un administrador.");
  }
  if (!Number.isInteger(monto) || (monto === 0 && resolverRevision !== true)) throw fallo("invalid-argument", "Monto inválido.");
  if (typeof motivo !== "string" || !motivo.trim()) throw fallo("invalid-argument", "Falta el motivo.");
  const saldo = saldoDe(estado);
  const saldoNuevo = Math.max(0, saldo + monto);
  return {
    saldo: saldoNuevo,
    movimiento: { tipo: "ajuste", monto: saldoNuevo - saldo, saldoResultante: saldoNuevo, motivo: motivo.trim() },
  };
}

/**
 * En modo nuevo, ¿[uid] queda fuera del reparto y del mapa? Solo cuenta el
 * nivel "puede recibir": el saldo no (RF-16). Antes de la entrada en vigor
 * nadie sale por esto (el reparto de hoy sigue igual).
 */
function debeSalir(config, uid, estado, ahora) {
  return modoNuevo(config, uid, ahora) && !puedeRecibir(estado, ahora, config);
}

/** ¿Este cambio de `conductores_estado/{uid}` le quita el nivel de recibir? (RF-65) */
function pierdeRecibir(config, uid, antes, despues, ahora) {
  return modoNuevo(config, uid, ahora) && puedeRecibir(antes, ahora, config) && !puedeRecibir(despues, ahora, config);
}

/** Cuánto reintenta la tarea programada un cobro sin aplicar (RF-13). */
const PLAZO_COBRO_MS = 72 * 60 * 60 * 1000;

/**
 * ¿La `carreraActiva` lleva 72 h asignada sin liquidarse? Entonces queda
 * `porRevisar` para un ajuste del administrador y la tarea deja de
 * reintentarla (`carreraActiva.revisar`), para no cobrar encima del ajuste.
 * Una de la fase previa no se cobra: nunca pasa a revisión (D-16).
 */
function cobroVencido(estado, ahora) {
  const activa = estado && estado.carreraActiva;
  const asignadaEn = activa && !activa.revisar && !activa.previa ? ms(activa.asignadaEn) : null;
  return asignadaEn != null && asignadaEn + PLAZO_COBRO_MS <= ahora;
}

/**
 * Uid de [presencias] (`conductores_conectados`) que salen al activar la
 * entrada en vigor: los que no cumplen el nivel de recibir según [estados]
 * (`conductores_estado` por uid; sin documento = sin validar). Los validados
 * siguen en el mapa sin reconectarse (D-9b, RF-65). Con [config]
 * (`config/comision`), también la exigencia de tarjeta (004 D-20).
 */
function presenciasAQuitar(presencias, estados, ahora, config = null) {
  return presencias.filter((uid) => !puedeRecibir(estados && estados[uid], ahora, config));
}

module.exports = {
  PORCENTAJE,
  PLAZO_COBRO_MS,
  calcularCobro,
  liquidar,
  liberarEnRevision,
  cerrarRevision,
  acreditarRecarga,
  ajuste,
  debeSalir,
  pierdeRecibir,
  presenciasAQuitar,
  cobroVencido,
};
