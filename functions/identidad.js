// Transiciones de la identidad del conductor (spec 002).
//
// Solo calcula: quien llama lee `conductores_estado/{uid}` y escribe los
// `cambios` devueltos (y la `decision` en `decisiones/`) en la misma
// transacción. `null` = no hay nada que escribir. Los errores llevan `codigo`
// para que la función invocable los pase a la app. Al final, las rutas de
// Storage y los textos de los avisos que usan las funciones de `index.js`.

const { fallo } = require("./condicion_conductor");

const MAX_INTENTOS = 3;

const texto = (v) => typeof v === "string" && v.trim() !== "";
const identidadDe = (estado) => (estado && estado.identidad) || "sin_validar";
const usados = (estado) => Number(estado && estado.intentosUsados) || 0;

const intentosRestantes = (estado) => Math.max(0, MAX_INTENTOS - usados(estado));

// Un id que no sale de su carpeta de Storage: sin barras ni puntos.
const idValido = (id) => typeof id === "string" && /^[A-Za-z0-9_-]{1,64}$/.test(id);

/** La foto de perfil propuesta, con las mismas claves que lee `asignacion.js`. */
function fotoDePerfil(perfil) {
  const p = perfil || {};
  for (const v of [p.foto, p.fotoUrl, p.photoUrl]) if (texto(v)) return v.trim();
  return null;
}

/**
 * Solo un conductor valida su identidad. El rol se lee como en la app:
 * `rol`, luego `role` y, en cuentas viejas, `tipoUsuario`.
 */
function revisarEsConductor(perfil) {
  const p = perfil || {};
  const rol = [p.rol, p.role, p.tipoUsuario].find(texto);
  if (!rol || rol.trim().toLowerCase() !== "conductor") throw fallo("no_conductor");
}

/** Autorización expresa de las capturas, con la versión del texto (RF-8). */
function autorizar(version, ahora) {
  if (!texto(version)) throw fallo("argumento");
  return { autorizacion: { version, en: ahora } };
}

/**
 * Envío completo a revisión (RF-13). Repetir el mismo [envioId] no hace nada;
 * otro mientras uno está en revisión, error (RF-24). [fotoPerfil] es la URL
 * de `usuarios.foto` que se compara: la que se aprueba.
 */
function enviar(estado, { envioId, capturas, referencia, fotoPerfil }, ahora) {
  if (!idValido(envioId)) throw fallo("argumento");
  const identidad = identidadDe(estado);
  if (identidad === "bloqueada") throw fallo("bloqueada");
  if (!estado || !estado.autorizacion) throw fallo("sin_autorizacion");
  if (identidad === "validada") throw fallo("ya_validada");
  if (identidad === "en_revision") {
    if (estado.envio && estado.envio.id === envioId) return null;
    throw fallo("en_revision");
  }
  return { identidad: "en_revision", envio: { id: envioId, enviadoEn: ahora, capturas, referencia, fotoPerfil } };
}

/**
 * Decisión del administrador sobre el envío [envioId] que vio (RF-18, RF-19,
 * RF-21, RF-23, RF-24). Aprobar valida, activa y publica [foto] (la copia en
 * `fotos_aprobadas/`); el ciclo termina y los intentos vuelven a 3. Solo el
 * rechazo por `fotos` gasta un intento; al tercero queda bloqueada.
 *
 * Al aprobar copia `deshabilitado` de [perfil] (`usuarios`) y la pausa de
 * [sancion] (`sanciones_conductores`): sus disparadores solo copian cuando
 * cambian, y quien ya estaba deshabilitado o en pausa no tiene la copia.
 */
function decidir(estado, { envioId, decision, tipo, motivo, foto, por, perfil, sancion }, ahora) {
  if (identidadDe(estado) !== "en_revision" || !estado.envio || estado.envio.id !== envioId) {
    throw fallo("ya_resuelto");
  }
  const registro = (t, m) => ({ envioId, decision, tipo: t, motivo: m, por, en: ahora });

  if (decision === "aprobar") {
    if (!foto || !texto(foto.url) || !texto(foto.path)) throw fallo("argumento");
    // La foto cambió y el disparador todavía no descartó el envío (RF-31).
    if (perfil && fotoDePerfil(perfil) !== estado.envio.fotoPerfil) throw fallo("foto_cambio");
    return {
      cambios: {
        identidad: "validada",
        envio: null,
        intentosUsados: 0,
        ultimoRechazo: null,
        activadoEn: estado.activadoEn ?? ahora,
        fotoAprobadaUrl: foto.url,
        fotoAprobadaPath: foto.path,
        fotoPerfilAprobada: estado.envio.fotoPerfil,
        deshabilitado: (perfil && perfil.deshabilitado) === true,
        pausadoHasta: (sancion && sancion.bloqueadoHasta) ?? null,
      },
      decision: registro(null, null),
    };
  }

  if (decision !== "rechazar" || !["fotos", "datos"].includes(tipo) || !texto(motivo)) {
    throw fallo("argumento");
  }
  const intentosUsados = usados(estado) + (tipo === "fotos" ? 1 : 0);
  return {
    cambios: {
      identidad: intentosUsados >= MAX_INTENTOS ? "bloqueada" : "rechazada",
      envio: null,
      intentosUsados,
      ultimoRechazo: { tipo, motivo: motivo.trim(), en: ahora },
    },
    decision: registro(tipo, motivo.trim()),
  };
}

/** Lo hace un administrador desde soporte: 3 intentos nuevos, sin aprobar (RF-22). */
function desbloquear(estado) {
  if (identidadDe(estado) !== "bloqueada") throw fallo("no_bloqueada");
  return { identidad: "sin_validar", intentosUsados: 0 };
}

/**
 * `usuarios.foto` cambió a [fotoNueva] (RF-26, RF-31, RF-32). Desde validada,
 * sin validar con 3 intentos nuevos; en revisión, el envío se descarta sin
 * gastar intento (era de otra foto). Rechazada, bloqueada o sin validar no
 * cambian: los intentos siguen contando.
 */
function cambioDeFoto(estado, fotoNueva) {
  const identidad = identidadDe(estado);
  if (identidad === "validada" && fotoNueva !== estado.fotoPerfilAprobada) {
    return { identidad: "sin_validar", intentosUsados: 0 };
  }
  if (identidad === "en_revision" && estado.envio && fotoNueva !== estado.envio.fotoPerfil) {
    return { identidad: "sin_validar", envio: null };
  }
  return null;
}

/** Sin autorización ni envío; no quita un bloqueo ni devuelve intentos (RF-37). */
function retirarAutorizacion(estado) {
  return {
    autorizacion: null,
    envio: null,
    ...(identidadDe(estado) === "bloqueada" ? {} : { identidad: "sin_validar" }),
  };
}

/** Como retirar, y la foto aprobada deja de publicarse (RF-37, RF-38). */
function cuentaEliminada(estado) {
  return { ...retirarAutorizacion(estado), fotoAprobadaUrl: null, fotoAprobadaPath: null, fotoPerfilAprobada: null };
}

// --- Storage y avisos (002-T3) ---

const CAPTURAS = ["1.jpg", "2.jpg", "3.jpg"];

/**
 * Ruta en Storage de una URL de descarga de Firebase, solo si está en la
 * carpeta del propio conductor (`usuarios/{uid}/`): la foto de Google o de
 * Apple no se puede copiar para comparar (RF-10).
 */
function rutaEnStorage(url, uid) {
  if (!texto(url)) return null;
  const m = /\/o\/([^?#]+)/.exec(url);
  if (!m) return null;
  let ruta;
  try {
    ruta = decodeURIComponent(m[1]);
  } catch {
    return null;
  }
  return ruta.startsWith(`usuarios/${uid}/`) && !ruta.includes("..") ? ruta : null;
}

function rutasEnvio(uid, envioId) {
  const carpeta = `validaciones/${uid}/${envioId}/`;
  return { capturas: CAPTURAS.map((c) => carpeta + c), referencia: `${carpeta}referencia.jpg` };
}

/** Un envío incompleto no llega a revisión (RF-13). */
function revisarCapturas(capturas, existentes) {
  const hay = new Set(existentes);
  if (!capturas.every((c) => hay.has(c))) throw fallo("incompleto");
}

/** Archivos de envíos sin terminar (la app se cerró a mitad de las capturas). */
function sobrantes(uid, envioId, nombres) {
  const propia = `validaciones/${uid}/${envioId}/`;
  return nombres.filter((n) => n.startsWith(`validaciones/${uid}/`) && !n.startsWith(propia));
}

/**
 * Carpetas que se borran (RF-37, RF-38): las capturas al decidir, al retirar
 * y al descartar un envío por cambio de foto; al eliminar la cuenta
 * ([conFotoAprobada]), además la foto aprobada. Con barra final, para no
 * arrastrar las de otro uid.
 */
function carpetasABorrar(uid, { conFotoAprobada = false } = {}) {
  if (!idValido(uid)) throw fallo("argumento");
  const capturas = `validaciones/${uid}/`;
  return conFotoAprobada ? [capturas, `fotos_aprobadas/${uid}/`] : [capturas];
}

const rutaAprobada = (uid, envioId) => `fotos_aprobadas/${uid}/${envioId}.jpg`;

/**
 * URL pública con el token que pone el servidor en los metadatos
 * (`firebaseStorageDownloadTokens`): la misma forma que da `getDownloadURL`
 * en la app, así la leen también las versiones viejas.
 */
const urlDescarga = (bucket, ruta, token) =>
  `https://firebasestorage.googleapis.com/v0/b/${bucket}/o/${encodeURIComponent(ruta)}?alt=media&token=${token}`;

/**
 * Título y texto de cada aviso; [previa]: el conductor está en la fase previa
 * (antes de su modo nuevo). Sin el motivo del rechazo (lo escribe el
 * administrador y podría llevar un enlace): se lee en la app (RF-39).
 */
function aviso(tipo, { nombre, intentosRestantes: quedan, previa = false } = {}) {
  switch (tipo) {
    case "identidad_por_revisar":
      return { title: "Nuevo conductor por validar", body: `${texto(nombre) ? nombre.trim() : "Un conductor"} envió sus fotos para validar su identidad.` };
    case "identidad_aprobada":
      // En la fase previa ya recibía: la aprobación le deja aceptar (002 RF-18, RF-47).
      return {
        title: "Identidad validada",
        body: previa ? "Un administrador aprobó tus fotos. Ya puedes aceptar solicitudes." : "Ya puedes recibir solicitudes en Ride.",
      };
    case "identidad_rechazada":
      return {
        title: "Revisa tu validación de identidad",
        body: quedan > 0
          ? `Abre Ride para ver qué corregir. Te ${quedan === 1 ? "queda 1 intento" : `quedan ${quedan} intentos`}.`
          : "Abre Ride y escríbenos por el chat de soporte para continuar.",
      };
    case "identidad_desbloqueada":
      return { title: "Puedes validar tu identidad", body: "Abre Ride y envía tus fotos de nuevo." };
    default:
      throw fallo("argumento");
  }
}

module.exports = {
  MAX_INTENTOS,
  fotoDePerfil,
  rutaEnStorage,
  rutasEnvio,
  revisarCapturas,
  sobrantes,
  carpetasABorrar,
  rutaAprobada,
  urlDescarga,
  aviso,
  intentosRestantes,
  revisarEsConductor,
  autorizar,
  enviar,
  decidir,
  desbloquear,
  cambioDeFoto,
  retirarAutorizacion,
  cuentaEliminada,
};
