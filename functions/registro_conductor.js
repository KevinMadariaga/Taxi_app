// Registro de conductor y activación (spec 004, D-6, D-7, D-9, D-11, D-24, D-32).
//
// Solo calcula, como `identidad.js`: quien llama lee `usuarios/{uid}` y
// `conductores_estado/{uid}` y escribe los cambios devueltos en una
// transacción. `null` = no hay nada que escribir.

const { fallo, ms } = require("./condicion_conductor");

const texto = (v) => typeof v === "string" && v.trim() !== "";
const minusculas = (v) => (texto(v) ? v.trim().toLowerCase() : null);

/** Rol como lo lee la app: `rol`, luego `role` y, en cuentas viejas, `tipoUsuario`. */
function rolCuenta(perfil) {
  const p = perfil || {};
  return minusculas([p.rol, p.role, p.tipoUsuario].find(texto));
}

/** Placa en la raíz (vehículo en uso) o en algún `vehiculos.*`. */
function tienePlaca(perfil) {
  const p = perfil || {};
  if (texto(p.placa)) return true;
  const vehiculos = p.vehiculos && typeof p.vehiculos === "object" ? Object.values(p.vehiculos) : [];
  return vehiculos.some((v) => v && texto(v.placa));
}

/**
 * "Pidió ser conductor" con vehículo y placa. Un rechazo o un "Quitar
 * conductor" lo ponen en false, así que también dice "no rechazado ni quitado
 * después" (D-7).
 */
const registroEnviado = (perfil) => !!perfil && perfil.solicitudConductor === true && tienePlaca(perfil);

/**
 * ¿La decisión sobre las fotos decide también el registro? (004 RF-16): en
 * modo conductor, o en modo cliente si lo envió la app con su tarjeta
 * (respuesta 32). Uno viejo escrito en el perfil no entra en modo cliente.
 */
function registroPorDecidir(estado, perfil) {
  if (!registroEnviado(perfil)) return false;
  const rol = rolCuenta(perfil);
  return rol === "conductor" || (rol === "cliente" && !!estado && !!estado.registro && estado.registro.origen === "app");
}

/** Cada "Ser conductor" completado: la marca pasa a true o cambia su fecha (RF-33). */
function esEnvioDeRegistro(antes, despues) {
  if (!despues || despues.solicitudConductor !== true) return false;
  if (!antes || antes.solicitudConductor !== true) return true;
  return ms(antes.solicitudConductorAt) !== ms(despues.solicitudConductorAt);
}

/**
 * El envío, anotado en `conductores_estado` (D-6). Pendiente (entra en la
 * lista sin fotos) solo si la identidad ya estaba validada y no hay
 * activación; si no, se decide con las fotos. [origen]: `'app'` si lo
 * registró `tarjetaEnviar` con la tarjeta [tarjeta] (tipo), `'perfil'` si se
 * escribió directo en el perfil (1.0.13): "Sin tarjeta de propiedad" (D-24).
 */
function cambiosPorEnvio(estado, ahora, origen = "perfil", tarjeta = null) {
  const conIdentidad = !!estado && estado.identidad === "validada";
  return {
    registro: {
      enviadoEn: ahora,
      conIdentidad,
      pendiente: conIdentidad && estado.activadoEn == null,
      rechazo: null,
      decididoPor: null,
      decididoEn: null,
      origen,
      tarjeta,
    },
  };
}

/**
 * "Quitar conductor" del panel 1.0.13 (D-11): en una misma escritura de un
 * perfil existente el rol queda en cliente y además `solicitudConductor`
 * pasa de true a false o `tipoUsuario` pasa a cliente. Cambiar a modo
 * cliente solo escribe `rol`.
 */
function esQuitarDePanelAnterior(antes, despues) {
  if (!antes || !despues || rolCuenta(despues) !== "cliente") return false;
  // El rechazo del servidor a quien está en modo cliente solo pone la
  // solicitud en false; el panel siempre escribe además `updatedAt`.
  const rechazoDelServidor = rolCuenta(antes) === "cliente" && ms(antes.updatedAt) === ms(despues.updatedAt);
  const dejaSolicitud = antes.solicitudConductor === true && despues.solicitudConductor !== true && !rechazoDelServidor;
  const pasaACliente = minusculas(despues.tipoUsuario) === "cliente" && minusculas(antes.tipoUsuario) !== "cliente";
  return dejaSolicitud || pasaACliente;
}

/** ¿Le queda alguna tarjeta o la marca? (`tarjetas` borradas = null o sin tipos). */
const tieneTarjetas = (estado) =>
  estado.tarjetaEnUso === true || estado.tarjetaSueltaDesde != null ||
  (!!estado.tarjetas && Object.values(estado.tarjetas).some((t) => t != null));

/**
 * Quita la activación, el registro pendiente y todas las tarjetas (aprobadas
 * y en revisión, D-32), con quién, cuándo y de dónde (`quitar_conductor`,
 * `panel_anterior`). `null` si no hay nada que quitar: así las escrituras
 * del propio servidor no se registran dos veces. No toca la identidad.
 * [borrar]: el valor que borra `tarjetaSueltaDesde` (`FieldValue.delete()`).
 * Las fotos (`tarjetas.carpetaTarjetas(uid)`) las borra quien llama.
 */
function quitarActivacion(estado, { origen, por, borrar = null }, ahora) {
  if (!estado) return null;
  const pendiente = !!estado.registro && estado.registro.pendiente === true;
  // Sin la fecha, la app deja de mostrarlo "en revisión" a quien no está validado.
  const enviado = !!estado.registro && estado.registro.enviadoEn != null;
  if (estado.activadoEn == null && !pendiente && !enviado && !tieneTarjetas(estado)) return null;
  return {
    activadoEn: null,
    registro: { pendiente: false, ...(enviado ? { enviadoEn: null } : {}) },
    activacionQuitada: { origen, por: por ?? null, en: ahora },
    tarjetas: null,
    tarjetaEnUso: false,
    ...(estado.tarjetaSueltaDesde != null ? { tarjetaSueltaDesde: borrar } : {}),
  };
}

/**
 * Decisión sobre un registro sin fotos (RF-33, D-9): solo con la identidad
 * validada y el registro pendiente; vale la primera. Rechazar devuelve en
 * `perfil` lo que se escribe en `usuarios/{uid}` en la misma transacción.
 */
function decidirRegistro(estado, { decision, motivo, por }, ahora) {
  if (!estado || estado.identidad !== "validada" || !estado.registro || estado.registro.pendiente !== true) {
    throw fallo("ya_resuelto");
  }
  const anotar = (m) => ({ envioId: null, decision, tipo: "registro", motivo: m, por, en: ahora });
  if (decision === "aprobar") {
    return {
      cambios: { activadoEn: ahora, registro: { pendiente: false, rechazo: null, decididoPor: por, decididoEn: ahora } },
      perfil: null,
      decision: anotar(null),
    };
  }
  if (decision !== "rechazar" || !texto(motivo)) throw fallo("argumento");
  const m = motivo.trim();
  return {
    cambios: { registro: { pendiente: false, rechazo: { motivo: m, por, en: ahora }, decididoPor: por, decididoEn: ahora } },
    perfil: { solicitudConductor: false },
    decision: anotar(m),
  };
}

/**
 * Rechazo del registro por el vehículo (respuesta 33): lo que se vacía en
 * `usuarios/{uid}` para que ponga otra foto, modelo y color. La placa se
 * queda: es la de la tarjeta. [foto]: la que sobra en Storage; `null` si
 * también es la de perfil o la de otro vehículo. [vehiculo]: el tipo de una
 * tarjeta suelta; sin él, el del registro.
 */
function vaciarVehiculo(estado, perfil, vehiculo = null) {
  const p = perfil || {};
  const tipo = vehiculo || (estado && estado.registro && estado.registro.tarjeta) || minusculas(p.tipoVehiculo);
  const vehiculos = p.vehiculos && typeof p.vehiculos === "object" ? p.vehiculos : {};
  const suyo = ["carro", "moto"].includes(tipo) ? vehiculos[tipo] : null;
  const enRaiz = !tipo || !texto(p.tipoVehiculo) || minusculas(p.tipoVehiculo) === tipo;
  const foto = [suyo && suyo.foto, enRaiz ? p.fotoVehiculo : null].find(texto) || null;
  const otras = [p.foto, p.fotoUrl, p.photoUrl, enRaiz ? null : p.fotoVehiculo,
    ...Object.entries(vehiculos).filter(([t]) => t !== tipo).map(([, v]) => v && v.foto)];
  return {
    cambios: {
      ...(suyo ? { [`vehiculos.${tipo}.foto`]: "", [`vehiculos.${tipo}.modelo`]: "", [`vehiculos.${tipo}.color`]: "" } : {}),
      ...(enRaiz ? { fotoVehiculo: "", modeloVehiculo: "", colorVehiculo: "" } : {}),
      ...(enRaiz && texto(p.vehiclePhotoUrl) ? { vehiclePhotoUrl: "" } : {}),
    },
    foto: otras.includes(foto) ? null : foto,
  };
}

module.exports = {
  rolCuenta,
  tienePlaca,
  registroEnviado,
  registroPorDecidir,
  esEnvioDeRegistro,
  cambiosPorEnvio,
  esQuitarDePanelAnterior,
  quitarActivacion,
  decidirRegistro,
  vaciarVehiculo,
};
