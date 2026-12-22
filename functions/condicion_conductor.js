// Condición única para trabajar como conductor (spec 001 RF-2, spec 002 RF-1).
//
// Dos niveles: "puede recibir y aparecer" (avisos, solicitudes abiertas y
// presencia; el saldo no cuenta) y "puede aceptar o contraofertar" (además,
// sin otra carrera activa y con el saldo exigido, salvo en su primera carrera).
// La usan las funciones de asignación, el reparto de avisos y el borrado de
// presencias. `firestore.rules` repite solo el primer nivel, con los mismos
// campos de `conductores_estado/{uid}`, y `rules-tests` recorre `CASOS`.

const SALDO_MINIMO = 2000;

/** Milisegundos de un Timestamp de Firestore, un Date o un número; si no, null. */
function ms(valor) {
  if (valor == null) return null;
  if (typeof valor === "number") return valor;
  if (typeof valor.toMillis === "function") return valor.toMillis();
  if (valor instanceof Date) return valor.getTime();
  return null;
}

/** Saldo de `conductores_estado/{uid}`, nunca negativo; sin documento, $0. */
const saldoDe = (estado) => Math.max(0, Number(estado && estado.saldo) || 0);

/**
 * Error de una regla de negocio. `code`: el de `HttpsError` que devuelve la
 * función (comisiones, Wompi); `codigo`: el motivo que `conCodigo` pasa a la
 * app (identidad). Los dos con el mismo valor.
 */
const fallo = (codigo, mensaje = codigo) => Object.assign(new Error(mensaje), { code: codigo, codigo });

/**
 * Desde cuándo rige el modo nuevo para [uid]: la entrada en vigor o, antes,
 * su fecha en el grupo de prueba (`config/comision.pruebas`). La más antigua.
 */
function desde(config, uid) {
  const fechas = [ms(config && config.entradaEnVigor), ms(config && config.pruebas && config.pruebas[uid])]
    .filter((f) => f != null);
  return fechas.length ? Math.min(...fechas) : null;
}

function modoNuevo(config, uid, ahora) {
  const inicio = desde(config, uid);
  return inicio != null && inicio <= ahora;
}

/** Nivel "puede recibir y aparecer". Sin documento = sin validar. */
function puedeRecibir(estado, ahora) {
  if (!estado || estado.identidad !== "validada") return false;
  if (estado.deshabilitado === true) return false;
  const pausa = ms(estado.pausadoHasta);
  return pausa == null || pausa <= ahora;
}

/**
 * Precio con el que quedó asignada, sin la penalización por cancelar en ruta
 * (`penalizaciones.js` reescribe `tarifa.total` y guarda el original).
 * Con contraoferta, `tarifa.total` ya es la contraoferta.
 */
function valorPactado(solicitud) {
  const ajuste = solicitud && solicitud.ajustePenalizacion;
  const bruto = ajuste && ajuste.valorOriginal != null
    ? ajuste.valorOriginal
    : solicitud && solicitud.tarifa && solicitud.tarifa.total;
  const valor = Number(bruto);
  return bruto != null && Number.isFinite(valor) && valor > 0 ? valor : null;
}

/** 10 % al peso; las mitades hacia arriba ($655,5 → $656). */
const comision = (valor) => Math.round(valor / 10);

const saldoExigido = (valor) => Math.max(SALDO_MINIMO, comision(valor));

/**
 * Nivel "puede aceptar o contraofertar" para una carrera de [valor].
 * `estadoCarreraActiva`: estado normalizado de la solicitud de
 * `estado.carreraActiva` (null si ya no existe). Si está completada y sin
 * cobrar, se decide como si el cobro ya se hubiera aplicado (RF-68).
 * `gratis`: carrera gratis de un cliente (spec 003), comisión $0.
 */
function puedeAceptar(estado, valor, ahora, { estadoCarreraActiva = null, gratis = false } = {}) {
  const exigido = gratis ? SALDO_MINIMO : saldoExigido(valor);
  let saldo = saldoDe(estado);
  const resultado = (ok, motivo) => ({ ok, motivo, saldoExigido: exigido, saldoDisponible: saldo });

  if (!puedeRecibir(estado, ahora)) return resultado(false, "no_habilitado");

  let primeraDisponible = !estado.primeraCarreraUsada;
  const pendiente = estado.carreraActiva;
  if (pendiente) {
    if (estadoCarreraActiva === "completado") {
      if (pendiente.primera) primeraDisponible = false;
      else saldo = Math.max(0, saldo - comision(Number(pendiente.valor) || 0));
    } else if (!["cancelado", "sin respuesta", null].includes(estadoCarreraActiva)) {
      // Activa o en un estado que no se reconoce: no se arriesga a asignar dos.
      return resultado(false, "carrera_activa");
    }
  }

  if (primeraDisponible || saldo >= exigido) return resultado(true, null);
  return resultado(false, "saldo");
}

// Tabla de casos de RF-2 compartida con `rules-tests` (solo el nivel de
// recibir llega a las reglas). `estado(ahora)` arma `conductores_estado/{uid}`.
const HORA = 60 * 60 * 1000;
const YA_USO_PRIMERA = { primeraCarreraUsada: "anterior" };
const validado = (extra = {}) => () => ({ identidad: "validada", saldo: 0, ...extra });
const caso = (nombre, estado, valor, recibir, aceptar, motivo, opciones) =>
  ({ nombre, estado, valor, opciones, recibir, aceptar, motivo });

const CASOS = [
  caso("sin documento", () => undefined, 6000, false, false, "no_habilitado"),
  ...["sin_validar", "en_revision", "rechazada", "bloqueada"].map((identidad) =>
    caso(`identidad ${identidad} con saldo`, () => ({ identidad, saldo: 50000 }), 6000, false, false, "no_habilitado")),
  caso("validado deshabilitado", validado({ saldo: 50000, deshabilitado: true }), 6000, false, false, "no_habilitado"),
  caso("validado en pausa", (ahora) => ({ identidad: "validada", saldo: 50000, pausadoHasta: new Date(ahora + HORA) }),
    6000, false, false, "no_habilitado"),
  caso("pausa vencida", (ahora) => ({ identidad: "validada", saldo: 50000, ...YA_USO_PRIMERA, pausadoHasta: new Date(ahora - HORA) }),
    6000, true, true, null),
  caso("primera carrera con $0", validado(), 25000, true, true, null),
  caso("$0 tras la primera", validado(YA_USO_PRIMERA), 6000, true, false, "saldo"),
  caso("$1.999 tras la primera", validado({ ...YA_USO_PRIMERA, saldo: 1999 }), 6000, true, false, "saldo"),
  caso("$2.000 y carrera de $6.000", validado({ ...YA_USO_PRIMERA, saldo: 2000 }), 6000, true, true, null),
  caso("$2.000 y carrera de $25.000", validado({ ...YA_USO_PRIMERA, saldo: 2000 }), 25000, true, false, "saldo"),
  caso("$2.500 y carrera de $25.000", validado({ ...YA_USO_PRIMERA, saldo: 2500 }), 25000, true, true, null),
  caso("$1.999 y carrera gratis", validado({ ...YA_USO_PRIMERA, saldo: 1999 }), 6000, true, false, "saldo", { gratis: true }),
  caso("$2.000 y carrera gratis", validado({ ...YA_USO_PRIMERA, saldo: 2000 }), 30000, true, true, null, { gratis: true }),
  caso("otra carrera activa", validado({ ...YA_USO_PRIMERA, saldo: 50000, carreraActiva: { id: "s1", valor: 6000, primera: false } }),
    6000, true, false, "carrera_activa", { estadoCarreraActiva: "en ruta" }),
  caso("comisión pendiente sin cobrar", validado({ ...YA_USO_PRIMERA, saldo: 2500, carreraActiva: { id: "s1", valor: 6000, primera: false } }),
    6000, true, false, "saldo", { estadoCarreraActiva: "completado" }),
  caso("primera pendiente sin marcar", validado({ carreraActiva: { id: "s1", valor: 6000, primera: true } }),
    6000, true, false, "saldo", { estadoCarreraActiva: "completado" }),
  caso("primera cancelada sigue disponible", validado({ carreraActiva: { id: "s1", valor: 6000, primera: true } }),
    6000, true, true, null, { estadoCarreraActiva: "cancelado" }),
];

module.exports = {
  SALDO_MINIMO,
  ms,
  saldoDe,
  fallo,
  desde,
  modoNuevo,
  puedeRecibir,
  valorPactado,
  comision,
  saldoExigido,
  puedeAceptar,
  CASOS,
};
