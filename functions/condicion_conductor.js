// Condición única para trabajar como conductor (spec 001 RF-2, spec 002 RF-1).
//
// Dos niveles: "puede recibir y aparecer" (avisos, solicitudes abiertas y
// presencia; el saldo no cuenta) y "puede aceptar o contraofertar" (además,
// sin otra carrera activa y con el saldo exigido, salvo en su primera carrera;
// en la fase previa, antes del modo nuevo, sin saldo).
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

/**
 * ¿Ya llegó el fin de la membresía? `config/comision.finMembresia` o la
 * entrada en vigor, la primera (Definiciones de la 001). La misma definición
 * que `membresiaTerminada` de `firestore.rules`. El grupo de prueba no cuenta.
 */
function membresiaTerminada(config, ahora) {
  return [ms(config && config.finMembresia), ms(config && config.entradaEnVigor)]
    .some((f) => f != null && f <= ahora);
}

/**
 * Qué copiar a `conductores_estado/{uid}.pruebaDesde` cuando cambia
 * `config/comision.pruebas` (D-18): `{uid: fecha}` para lo añadido o
 * cambiado y `{uid: null}` (borrar) para lo quitado. Así la app sabe su fecha
 * sin leer la lista. Un valor que no es fecha cuenta como quitado, igual que
 * en `desde`.
 */
function cambiosPruebas(antes, despues) {
  const viejas = (antes && antes.pruebas) || {};
  const nuevas = (despues && despues.pruebas) || {};
  const cambios = {};
  for (const uid of new Set([...Object.keys(viejas), ...Object.keys(nuevas)])) {
    const v = ms(viejas[uid]);
    const n = ms(nuevas[uid]);
    if (v === n) continue;
    cambios[uid] = n == null ? null : nuevas[uid];
  }
  return cambios;
}

/** Validado y activado como conductor (004 D-1). Sin documento = no. */
const validadoYActivado = (estado) =>
  !!estado && estado.identidad === "validada" && estado.activadoEn != null;

/** ¿`config/comision.exigirTarjeta` encendida? Sin el campo, apagada (004 D-20). */
const exigeTarjeta = (config) => !!config && config.exigirTarjeta === true;

/**
 * Nivel "puede recibir y aparecer". Sin documento = sin validar. Con la
 * exigencia de tarjeta en [config], además la marca `tarjetaEnUso` (004 D-21).
 */
function puedeRecibir(estado, ahora, config = null) {
  if (!validadoYActivado(estado)) return false;
  if (exigeTarjeta(config) && estado.tarjetaEnUso !== true) return false;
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

/** Comisión por carrera, en %. */
const PORCENTAJE = 5;

/** Al peso; las mitades hacia arriba ($327,5 → $328). */
const comision = (valor) => Math.round((valor * PORCENTAJE) / 100);

const saldoExigido = (valor) => Math.max(SALDO_MINIMO, comision(valor));

/** Estado de la identidad en `conductores_estado/{uid}`; sin documento ni campo, `sin_validar`. */
const identidadDe = (estado) => (estado && estado.identidad) || "sin_validar";

/**
 * Nivel "puede aceptar o contraofertar" para una carrera de [valor].
 * `estadoCarreraActiva`: estado normalizado de la solicitud de
 * `estado.carreraActiva` (null si ya no existe). Si está completada y sin
 * cobrar, se decide como si el cobro ya se hubiera aplicado (RF-68); si era
 * de la fase previa (`carreraActiva.previa`), no paga ni gasta la primera.
 * `gratis`: carrera gratis de un cliente (spec 003), comisión $0.
 * `previa`: fase previa (antes del modo nuevo): no se exige saldo (D-14).
 * `config`: `config/comision`; con la exigencia de tarjeta, `perfil` es
 * `usuarios/{uid}` leído en la misma transacción: además de la marca, su
 * placa de ese momento debe ser la aprobada (004 D-21), también en la fase previa.
 * Motivos: `identidad` (sin validar, D-15, o sin activar, 004 D-2), `tarjeta` (004 D-21),
 * `no_habilitado` (deshabilitado o en pausa), `carrera_activa` y `saldo`.
 */
function puedeAceptar(estado, valor, ahora, { estadoCarreraActiva = null, gratis = false, previa = false, config = null, perfil = null } = {}) {
  const exigido = gratis ? SALDO_MINIMO : saldoExigido(valor);
  let saldo = saldoDe(estado);
  const resultado = (ok, motivo) => ({ ok, motivo, saldoExigido: exigido, saldoDisponible: saldo });

  // Validado sin activar: el mismo motivo, que la 1.0.13 ya entiende (004 D-2).
  if (!validadoYActivado(estado)) return resultado(false, "identidad");
  if (exigeTarjeta(config)) {
    // Carga diferida: `tarjetas.js` usa este módulo.
    const { tarjetaEnUso } = require("./tarjetas");
    if (estado.tarjetaEnUso !== true || !tarjetaEnUso(perfil, estado.tarjetas)) return resultado(false, "tarjeta");
  }
  if (!puedeRecibir(estado, ahora)) return resultado(false, "no_habilitado");

  let primeraDisponible = !estado.primeraCarreraUsada;
  const pendiente = estado.carreraActiva;
  if (pendiente) {
    if (estadoCarreraActiva === "completado") {
      if (pendiente.previa) {
        // Fase previa: sin comisión ni primera gastada (D-16).
      } else if (pendiente.primera) primeraDisponible = false;
      else saldo = Math.max(0, saldo - comision(Number(pendiente.valor) || 0));
    } else if (!["cancelado", "sin respuesta", null].includes(estadoCarreraActiva)) {
      // Activa o en un estado que no se reconoce: no se arriesga a asignar dos.
      return resultado(false, "carrera_activa");
    }
  }

  if (previa || primeraDisponible || saldo >= exigido) return resultado(true, null);
  return resultado(false, "saldo");
}

// Tabla de casos de RF-2 compartida con `rules-tests` (solo el nivel de
// recibir llega a las reglas). `estado(ahora)` arma `conductores_estado/{uid}`.
// `aceptar`: en modo nuevo; `previa`: en la fase previa (sin saldo, D-14).
const HORA = 60 * 60 * 1000;
const YA_USO_PRIMERA = { primeraCarreraUsada: "anterior" };
const ACTIVADO = new Date(Date.UTC(2026, 11, 1));
const validado = (extra = {}) => () => ({ identidad: "validada", activadoEn: ACTIVADO, saldo: 0, ...extra });
const caso = (nombre, estado, valor, recibir, aceptar, previa, motivo, opciones) =>
  ({ nombre, estado, valor, opciones, recibir, aceptar, previa, motivo });
const PENDIENTE_PREVIA = { id: "s1", valor: 6000, primera: false, previa: true };

// Exigencia de tarjeta (004 RF-19, RF-38, CA-10): `opciones.config` es
// `config/comision`; `rules-tests` lo siembra en cada caso.
const EXIGE = { exigirTarjeta: true };
const PLACA = "ABC12D";
const PERFIL_MOTO = { rol: "conductor", tipoVehiculo: "moto", placa: "abc 12d" };
const TARJETA_MOTO = { moto: { estado: "aprobada", envioId: "t0", placa: PLACA } };
const conTarjeta = (extra = {}) => validado({ ...YA_USO_PRIMERA, saldo: 50000, tarjetaEnUso: true, tarjetas: TARJETA_MOTO, ...extra });
const sinTarjeta = validado({ ...YA_USO_PRIMERA, saldo: 50000 });

const CASOS = [
  caso("sin documento", () => undefined, 12000, false, false, false, "identidad"),
  ...["sin_validar", "en_revision", "rechazada", "bloqueada"].map((identidad) =>
    caso(`identidad ${identidad} con saldo`, () => ({ identidad, saldo: 50000 }), 12000, false, false, false, "identidad")),
  caso("activado sin validar", () => ({ identidad: "en_revision", activadoEn: ACTIVADO, saldo: 50000 }), 12000, false, false, false, "identidad"),
  caso("validado sin activar", () => ({ identidad: "validada", saldo: 50000, ...YA_USO_PRIMERA }), 12000, false, false, false, "identidad"),
  caso("validado deshabilitado", validado({ saldo: 50000, deshabilitado: true }), 12000, false, false, false, "no_habilitado"),
  caso("validado en pausa", (ahora) => ({ identidad: "validada", activadoEn: ACTIVADO, saldo: 50000, pausadoHasta: new Date(ahora + HORA) }),
    12000, false, false, false, "no_habilitado"),
  caso("pausa vencida", (ahora) => ({ identidad: "validada", activadoEn: ACTIVADO, saldo: 50000, ...YA_USO_PRIMERA, pausadoHasta: new Date(ahora - HORA) }),
    12000, true, true, true, null),
  caso("primera carrera con $0", validado(), 50000, true, true, true, null),
  caso("$0 tras la primera", validado(YA_USO_PRIMERA), 12000, true, false, true, "saldo"),
  caso("$1.999 tras la primera", validado({ ...YA_USO_PRIMERA, saldo: 1999 }), 12000, true, false, true, "saldo"),
  caso("$2.000 y carrera de $12.000", validado({ ...YA_USO_PRIMERA, saldo: 2000 }), 12000, true, true, true, null),
  caso("$2.000 y carrera de $50.000", validado({ ...YA_USO_PRIMERA, saldo: 2000 }), 50000, true, false, true, "saldo"),
  caso("$2.500 y carrera de $50.000", validado({ ...YA_USO_PRIMERA, saldo: 2500 }), 50000, true, true, true, null),
  caso("$1.999 y carrera gratis", validado({ ...YA_USO_PRIMERA, saldo: 1999 }), 12000, true, false, true, "saldo", { gratis: true }),
  caso("$2.000 y carrera gratis", validado({ ...YA_USO_PRIMERA, saldo: 2000 }), 30000, true, true, true, null, { gratis: true }),
  caso("otra carrera activa", validado({ ...YA_USO_PRIMERA, saldo: 50000, carreraActiva: { id: "s1", valor: 12000, primera: false } }),
    12000, true, false, false, "carrera_activa", { estadoCarreraActiva: "en ruta" }),
  caso("comisión pendiente sin cobrar", validado({ ...YA_USO_PRIMERA, saldo: 2500, carreraActiva: { id: "s1", valor: 12000, primera: false } }),
    12000, true, false, true, "saldo", { estadoCarreraActiva: "completado" }),
  caso("primera pendiente sin marcar", validado({ carreraActiva: { id: "s1", valor: 12000, primera: true } }),
    12000, true, false, true, "saldo", { estadoCarreraActiva: "completado" }),
  caso("primera cancelada sigue disponible", validado({ carreraActiva: { id: "s1", valor: 12000, primera: true } }),
    12000, true, true, true, null, { estadoCarreraActiva: "cancelado" }),
  caso("pendiente de la fase previa completada no resta", validado({ ...YA_USO_PRIMERA, saldo: 2000, carreraActiva: PENDIENTE_PREVIA }),
    12000, true, true, true, null, { estadoCarreraActiva: "completado" }),
  caso("pendiente de la fase previa no gasta la primera", validado({ carreraActiva: PENDIENTE_PREVIA }),
    50000, true, true, true, null, { estadoCarreraActiva: "completado" }),
  caso("carrera de la fase previa en curso", validado({ ...YA_USO_PRIMERA, saldo: 50000, carreraActiva: PENDIENTE_PREVIA }),
    12000, true, false, false, "carrera_activa", { estadoCarreraActiva: "en camino" }),
  // Con la exigencia de tarjeta.
  caso("exigencia apagada, aprobado sin tarjeta", sinTarjeta, 12000, true, true, true, null, { config: { exigirTarjeta: false } }),
  caso("exigencia sin valor, aprobado sin tarjeta", sinTarjeta, 12000, true, true, true, null, { config: {} }),
  caso("exigencia encendida, aprobado sin la marca", sinTarjeta, 12000, false, false, false, "tarjeta", { config: EXIGE }),
  caso("exigencia encendida, tarjeta en revisión", validado({ ...YA_USO_PRIMERA, saldo: 50000, tarjetaEnUso: false, tarjetas: { moto: { estado: "en_revision", placa: PLACA } } }),
    12000, false, false, false, "tarjeta", { config: EXIGE, perfil: PERFIL_MOTO }),
  caso("exigencia encendida, con la tarjeta del vehículo en uso", conTarjeta(), 12000, true, true, true, null, { config: EXIGE, perfil: PERFIL_MOTO }),
  caso("exigencia encendida, primera carrera con la tarjeta", validado({ tarjetaEnUso: true, tarjetas: TARJETA_MOTO }), 50000, true, true, true, null,
    { config: EXIGE, perfil: PERFIL_MOTO }),
  caso("exigencia encendida, sin validar con la marca", () => ({ identidad: "en_revision", activadoEn: ACTIVADO, saldo: 50000, tarjetaEnUso: true, tarjetas: TARJETA_MOTO }),
    12000, false, false, false, "identidad", { config: EXIGE, perfil: PERFIL_MOTO }),
  caso("exigencia encendida, deshabilitado con la marca", conTarjeta({ deshabilitado: true }), 12000, false, false, false, "no_habilitado",
    { config: EXIGE, perfil: PERFIL_MOTO }),
  // Solo funciones: la marca todavía no se recalculó, la placa del perfil del momento manda.
  caso("exigencia encendida, marca puesta y placa del perfil distinta", conTarjeta(), 12000, true, false, false, "tarjeta",
    { config: EXIGE, perfil: { ...PERFIL_MOTO, placa: "XYZ99Z" } }),
  caso("exigencia encendida, marca puesta y el perfil usa el otro tipo", conTarjeta(), 12000, true, false, false, "tarjeta",
    { config: EXIGE, perfil: { ...PERFIL_MOTO, tipoVehiculo: "carro" } }),
];

module.exports = {
  PORCENTAJE,
  SALDO_MINIMO,
  ms,
  saldoDe,
  fallo,
  desde,
  modoNuevo,
  membresiaTerminada,
  cambiosPruebas,
  puedeRecibir,
  valorPactado,
  comision,
  saldoExigido,
  puedeAceptar,
  identidadDe,
  CASOS,
};
