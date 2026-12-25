// Tarjeta de propiedad del vehículo (spec 004, RF-38 a RF-41; plan D-18 a D-31).
//
// Solo calcula, como `identidad.js`: quien llama lee `usuarios/{uid}` y
// `conductores_estado/{uid}`, escribe los `cambios` (y la `decision` en
// `decisiones/`) en una transacción y, después del commit, borra las carpetas
// de `borrar`. `null` = no hay nada que escribir.
//
// `conductores_estado/{uid}.tarjetas.{carro|moto}` = {estado ('en_revision',
// 'aprobada', 'rechazada'), envioId, placa (normalizada), frente, reverso
// (rutas; null tras borrar), enviadoEn, conRegistro, vehiculo ({foto, modelo}
// que se revisan con ella), cambioVehiculo (volvió a revisión porque
// cambiaron), rechazo, decididoPor, decididoEn}. Se escribe con `merge`: un tipo que no se toca no va en
// `cambios.tarjetas`, y uno borrado va en null. Además la marca
// `tarjetaEnUso` y `tarjetaSueltaDesde` (D-27). [borrar] es el valor que
// borra un campo (`FieldValue.delete()` en `index.js`): `tarjetaSueltaDesde`
// se borra, no se deja en null, para que salga de la consulta del panel.

const { fallo, ms } = require("./condicion_conductor");
const { cambiosPorEnvio } = require("./registro_conductor");
const { revisarRolValidable } = require("./identidad");

const TIPOS = ["carro", "moto"];
const UNA_HORA = 60 * 60 * 1000;

const texto = (v) => typeof v === "string" && v.trim() !== "";
const minusculas = (v) => (texto(v) ? v.trim().toLowerCase() : null);
const idValido = (id) => typeof id === "string" && /^[A-Za-z0-9_-]{1,64}$/.test(id);

/** Mayúsculas y sin espacios; vacía o sin texto, null. */
const normalizarPlaca = (v) => (texto(v) ? v.replace(/\s+/g, "").toUpperCase() : null);

const vehiculosDe = (perfil) => (perfil && perfil.vehiculos && typeof perfil.vehiculos === "object" ? perfil.vehiculos : null);

/**
 * El vehículo de la raíz del [perfil] (el que está en uso) si es de [tipo]:
 * los perfiles viejos lo tienen solo ahí, y añadir el otro no lo copia a
 * `vehiculos`. Sin `tipoVehiculo` vale para cualquiera, salvo que esa placa
 * ya sea la del otro. Sin placa, null.
 */
function deLaRaiz(perfil, tipo) {
  const placa = normalizarPlaca(perfil.placa);
  if (placa == null) return null;
  const tipoPerfil = minusculas(perfil.tipoVehiculo);
  if (tipoPerfil != null ? tipoPerfil !== tipo
    : Object.values(vehiculosDe(perfil) || {}).some((v) => v && normalizarPlaca(v.placa) === placa)) return null;
  return { placa, foto: [perfil.fotoVehiculo, perfil.vehiclePhotoUrl].find(texto), modelo: perfil.modeloVehiculo, color: perfil.colorVehiculo };
}

/** El vehículo [tipo] de "Mis vehículos" o, si no está ahí, el de la raíz (D-31). */
function vehiculoDe(perfil, tipo) {
  if (!perfil) return null;
  const vehiculos = vehiculosDe(perfil);
  return (vehiculos && vehiculos[tipo]) || deLaRaiz(perfil, tipo);
}

/** Placa normalizada del vehículo [tipo]. */
function placaDe(perfil, tipo) {
  const v = vehiculoDe(perfil, tipo);
  return v ? normalizarPlaca(v.placa) : null;
}

/** ¿Existe el vehículo [tipo]? Con placa o foto, como lo lista la app. */
function tieneVehiculo(perfil, tipo) {
  const v = vehiculoDe(perfil, tipo);
  return !!v && (texto(v.placa) || texto(v.foto));
}

/**
 * Lo que se revisa del vehículo [tipo] junto a su tarjeta: `{foto, modelo}`
 * (el modelo en minúsculas), con "" lo que falte. Del que está en uso manda
 * la raíz: es lo que ve el cliente (`copiaConductor`) y lo que muestra la app
 * (`_vehicles`).
 */
function loRevisado(perfil, tipo) {
  const v = vehiculoDe(perfil, tipo) || {};
  const tipoPerfil = minusculas(perfil && perfil.tipoVehiculo);
  const enUso = tipoPerfil === tipo || (tipoPerfil == null && normalizarPlaca(perfil && perfil.placa) === normalizarPlaca(v.placa));
  const raiz = enUso && perfil ? perfil : {};
  const foto = [raiz.fotoVehiculo, raiz.vehiclePhotoUrl, v.foto].find(texto);
  return { foto: foto ? foto.trim() : "", modelo: minusculas(raiz.modeloVehiculo) || minusculas(v.modelo) || "" };
}

/** Cada vehículo se revisa con su foto, su modelo y su tarjeta: ¿tiene [tipo] los dos primeros? */
function vehiculoCompleto(perfil, tipo) {
  const { foto, modelo } = loRevisado(perfil, tipo);
  return foto !== "" && modelo !== "";
}

/** ¿[ahora] trae otra foto u otro modelo que [visto]? Uno vacío no cuenta: aún no hay qué revisar. */
const cambioVehiculo = (visto, ahora) =>
  (ahora.foto !== "" && ahora.foto !== visto.foto) || (ahora.modelo !== "" && ahora.modelo !== visto.modelo);

/**
 * La revisión mostró [visto] (`{foto, modelo}`) del vehículo [tipo]: si ya no
 * es lo que tiene el [perfil], no se decide. Sin [visto] (panel anterior), no
 * se comprueba.
 */
function exigirVisto(perfil, tipo, visto) {
  if (!visto || typeof visto !== "object" || !TIPOS.includes(tipo)) return;
  const ahora = loRevisado(perfil, tipo);
  const foto = texto(visto.foto) ? visto.foto.trim() : "";
  if (foto !== ahora.foto || (minusculas(visto.modelo) || "") !== ahora.modelo) throw fallo("vehiculo_cambiado");
}

/**
 * La marca (D-18): una tarjeta aprobada con la placa de la raíz de [perfil]
 * normalizada y, si el perfil tiene `tipoVehiculo`, de ese tipo.
 */
function tarjetaEnUso(perfil, tarjetas) {
  const placa = normalizarPlaca(perfil && perfil.placa);
  if (placa == null || !tarjetas) return false;
  const tipoPerfil = minusculas(perfil.tipoVehiculo);
  return TIPOS.some((t) => {
    const tarjeta = tarjetas[t];
    return !!tarjeta && tarjeta.estado === "aprobada" && normalizarPlaca(tarjeta.placa) === placa &&
      (tipoPerfil == null || tipoPerfil === t);
  });
}

/**
 * `enviadoEn` de la tarjeta suelta en revisión más antigua (D-27); sin
 * ninguna, null. Una hora del servidor aún sin resolver va la última.
 */
function sueltaDesde(tarjetas) {
  let mejor = null;
  for (const t of TIPOS) {
    const tarjeta = tarjetas && tarjetas[t];
    if (!tarjeta || tarjeta.estado !== "en_revision" || tarjeta.conRegistro === true) continue;
    const orden = ms(tarjeta.enviadoEn) ?? Infinity;
    if (!mejor || orden < mejor.orden) mejor = { orden, valor: tarjeta.enviadoEn };
  }
  return mejor ? mejor.valor : null;
}

/** La marca y `tarjetaSueltaDesde` con las [tarjetas] que quedan (las de [estado] con el cambio). */
function marcas(estado, perfil, tarjetas, borrar) {
  const c = { tarjetaEnUso: tarjetaEnUso(perfil, tarjetas) };
  const desde = sueltaDesde(tarjetas);
  if (desde != null) c.tarjetaSueltaDesde = desde;
  else if (estado && estado.tarjetaSueltaDesde != null) c.tarjetaSueltaDesde = borrar;
  return c;
}

/** `cambios` con el [parche] de `tarjetas` (por tipo) y las marcas recalculadas. */
function conMarcas(estado, perfil, parche, borrar) {
  const tarjetas = { ...((estado && estado.tarjetas) || {}), ...parche };
  // Sin parche no va `tarjetas: {}`: con `merge`, un mapa vacío reemplazaría el mapa entero.
  return { ...(Object.keys(parche).length ? { tarjetas: parche } : {}), ...marcas(estado, perfil, tarjetas, borrar) };
}

function rutasTarjeta(uid, envioId) {
  if (!idValido(uid) || !idValido(envioId)) throw fallo("argumento");
  const carpeta = `tarjetas/${uid}/${envioId}/`;
  return { carpeta, frente: `${carpeta}frente.jpg`, reverso: `${carpeta}reverso.jpg` };
}

/** Todas las tarjetas de [uid] ("Quitar conductor", cuenta eliminada). Con barra final. */
function carpetaTarjetas(uid) {
  if (!idValido(uid)) throw fallo("argumento");
  return `tarjetas/${uid}/`;
}

/** Carpeta de las fotos de [tarjeta], si todavía las tiene. */
const fotosDe = (uid, tarjeta) =>
  tarjeta && (tarjeta.frente || tarjeta.reverso) ? [rutasTarjeta(uid, tarjeta.envioId).carpeta] : [];

/** Los mismos campos y valores que `UserFirestoreService._vehicleFields` de la app (D-23). */
function camposVehiculo(tipo, vehiculo, enUso) {
  const placa = vehiculo.placa.trim().toUpperCase();
  const modelo = texto(vehiculo.modelo) ? vehiculo.modelo.trim() : "";
  const color = texto(vehiculo.color) ? vehiculo.color.trim() : "";
  const foto = vehiculo.foto.trim();
  return {
    vehiculos: { [tipo]: { foto, placa, modelo, color } },
    ...(enUso ? { tipoVehiculo: tipo, fotoVehiculo: foto, placa, modeloVehiculo: modelo, colorVehiculo: color } : {}),
  };
}

/** [perfil] con [cambios] aplicados (solo lo que mira la marca). */
function aplicar(perfil, cambios) {
  if (!cambios) return perfil;
  return {
    ...perfil,
    ...cambios,
    vehiculos: { ...((perfil && perfil.vehiculos) || {}), ...cambios.vehiculos },
  };
}

const decisionDe = (envioId, tipo, tarjeta, decision, motivo, por, ahora) =>
  ({ envioId, decision, tipo: "tarjeta", vehiculo: tipo, placa: tarjeta.placa, motivo, por, en: ahora });

/** [vehiculo]: lo que se vio, ya comprobado; así un evento atrasado del perfil no la devuelve a revisión. */
const aprobar = (tarjeta, por, ahora, vehiculo = null) => ({ ...tarjeta, ...(vehiculo ? { vehiculo } : {}), estado: "aprobada", ...(tarjeta.cambioVehiculo ? { cambioVehiculo: false } : {}), rechazo: null, decididoPor: por, decididoEn: ahora });

function rechazar(tarjeta, motivo, por, ahora) {
  if (!texto(motivo)) throw fallo("argumento");
  return {
    ...tarjeta,
    estado: "rechazada",
    frente: null,
    reverso: null,
    rechazo: { motivo: motivo.trim(), por, en: ahora },
    decididoPor: por,
    decididoEn: ahora,
  };
}

/** Las tarjetas en revisión que iban con un registro que ya no las lleva: sueltas, salvo la de [salvo]. */
function sueltasDelRegistro(estado, salvo = null) {
  const parche = {};
  for (const t of TIPOS) {
    const tarjeta = estado && estado.tarjetas && estado.tarjetas[t];
    if (t !== salvo && tarjeta && tarjeta.estado === "en_revision" && tarjeta.conRegistro === true) {
      parche[t] = { ...tarjeta, conRegistro: false };
    }
  }
  return parche;
}

/**
 * Un registro sin tarjeta (1.0.13) reemplazó al que la llevaba: queda suelta
 * para que siga en la lista del administrador. `null` si no había.
 */
function soltarDelRegistro(estado, perfil, { borrar = null } = {}) {
  const parche = sueltasDelRegistro(estado);
  return Object.keys(parche).length ? conMarcas(estado, perfil, parche, borrar) : null;
}

/**
 * Envío de una tarjeta (D-23), por `tarjetaEnviar`, con las dos fotos ya
 * comprobadas en `tarjetas/{uid}/{envioId}/`:
 * - [registro]: "Ser conductor"; escribe en el perfil el [vehiculo] en uso,
 *   `rol`, `solicitudConductor`, su fecha y `servicioActivo`, y el registro
 *   con `origen: 'app'` y la tarjeta;
 * - [vehiculo] sin registro: vehículo nuevo o placa cambiada (RF-40), como
 *   `saveVehicle` ([enUso]);
 * - sin [vehiculo]: tarjeta suelta del vehículo [tipo] que ya tiene (RF-41).
 * La aprobada anterior de [tipo] se pierde y sus fotos se borran (D-25).
 * Con [registro], una suelta en revisión de [tipo] se reemplaza y sus fotos
 * se borran; si [envioId] es el de la tarjeta de [tipo] que ya tiene (suelta
 * en revisión o aprobada, de la misma placa), se reutiliza (respuesta 25):
 * `reutiliza: true`, sin fotos nuevas; rechazada o de otra placa,
 * `tarjeta_cambiada`. Devuelve `{estado, perfil, borrar, reutiliza}`
 * (`perfil`: lo que se escribe en `usuarios/{uid}`, o null); el mismo
 * [envioId] repetido (en revisión o ya aprobada), null: no crea ni borra; si
 * trae otra foto, modelo o color, solo el perfil (`repetido: true`).
 */
function envioTarjeta(estado, perfil, { uid, envioId, tipo, registro = false, vehiculo = null, enUso = false, borrar = null }, ahora) {
  if (!idValido(envioId) || !TIPOS.includes(tipo)) throw fallo("argumento");
  const rutas = rutasTarjeta(uid, envioId);
  if (registro && !vehiculo) throw fallo("argumento");
  if (vehiculo && (normalizarPlaca(vehiculo.placa) == null || !texto(vehiculo.foto))) throw fallo("argumento");
  revisarRolValidable(perfil);

  const actual = estado && estado.tarjetas && estado.tarjetas[tipo];
  const delRegistro = !!actual && actual.estado === "en_revision" && actual.conRegistro === true;
  const reutiliza = registro && !!actual && actual.envioId === envioId && !delRegistro;
  if (reutiliza) {
    const vale = ["en_revision", "aprobada"].includes(actual.estado) && normalizarPlaca(actual.placa) === normalizarPlaca(vehiculo.placa);
    if (!vale) throw fallo("tarjeta_cambiada");
  } else if (actual && ["en_revision", "aprobada"].includes(actual.estado) && actual.envioId === envioId) {
    // Reintento tras una respuesta perdida (aunque ya la aprobaron): sin
    // esto la aprobada se reemplazaría y borraría sus propias fotos. Lo que
    // corrigió del vehículo antes de reintentar sí se guarda; `perdidasPorPerfil`
    // lo pone en la revisión.
    if (!vehiculo || normalizarPlaca(vehiculo.placa) !== normalizarPlaca(actual.placa)) return null;
    const nuevos = camposVehiculo(tipo, vehiculo, registro || enUso);
    const v = nuevos.vehiculos[tipo];
    const color = (vehiculoDe(perfil, tipo) || {}).color;
    if (!cambioVehiculo(loRevisado(perfil, tipo), { foto: v.foto, modelo: minusculas(v.modelo) || "" }) &&
      (texto(color) ? color.trim() : "") === v.color) return null;
    return { estado: {}, perfil: { ...nuevos, updatedAt: ahora }, borrar: [], reutiliza: true, repetido: true };
  } else if (actual && actual.estado === "en_revision" && (!registro || delRegistro)) {
    throw fallo("tarjeta_en_revision");
  }
  const placa = vehiculo ? normalizarPlaca(vehiculo.placa) : placaDe(perfil, tipo);
  if (placa == null) throw fallo("sin_vehiculo");
  if (!vehiculo && !vehiculoCompleto(perfil, tipo)) throw fallo("vehiculo_incompleto");
  // Una tarjeta es de un solo vehículo: la misma placa no vale para carro y
  // moto. Sin activar, "Ser conductor" corrige el tipo y descarta la del otro.
  const otro = TIPOS.find((t) => t !== tipo);
  const delOtro = estado && estado.tarjetas && estado.tarjetas[otro];
  const repetida = !!delOtro && ["aprobada", "en_revision"].includes(delOtro.estado) && normalizarPlaca(delOtro.placa) === placa;
  if (repetida && (!registro || (estado && estado.activadoEn != null))) throw fallo("placa_repetida");
  const descartadas = repetida ? fotosDe(uid, delOtro) : [];

  let cambiosPerfil = null;
  if (vehiculo) {
    cambiosPerfil = { ...camposVehiculo(tipo, vehiculo, registro || enUso) };
    if (registro) {
      Object.assign(cambiosPerfil, { rol: "conductor", solicitudConductor: true, solicitudConductorAt: ahora, servicioActivo: false });
    }
    cambiosPerfil.updatedAt = ahora;
  }
  const registroCambios = registro ? cambiosPorEnvio(estado, ahora, "app", tipo) : {};
  // Ya activado no hay registro que decidir: la tarjeta va suelta, o no
  // saldría en ninguna lista del administrador.
  const conRegistro = registro && !(estado && estado.activadoEn != null);
  const otras = { ...(registro ? sueltasDelRegistro(estado, tipo) : {}), ...(repetida ? { [otro]: null } : {}) };

  if (reutiliza) {
    // La aprobada queda como está; la suelta vuelve al registro con su `enviadoEn`.
    // Con el registro se revisan la foto y el modelo de ahora; ya activado no
    // hay registro: si cambiaron, la devuelve a revisión `perdidasPorPerfil`.
    const vista = conRegistro ? { vehiculo: loRevisado(aplicar(perfil, cambiosPerfil), tipo) } : {};
    const parche = {
      ...otras,
      ...(actual.estado === "en_revision" ? { [tipo]: { ...actual, ...vista, conRegistro } }
        : conRegistro ? { [tipo]: { ...actual, ...vista } } : {}),
    };
    return {
      estado: { ...conMarcas(estado, aplicar(perfil, cambiosPerfil), parche, borrar), ...registroCambios },
      perfil: cambiosPerfil,
      borrar: descartadas,
      reutiliza: true,
    };
  }

  const nueva = {
    estado: "en_revision",
    envioId,
    placa,
    frente: rutas.frente,
    reverso: rutas.reverso,
    enviadoEn: ahora,
    conRegistro,
    vehiculo: loRevisado(aplicar(perfil, cambiosPerfil), tipo),
    cambioVehiculo: false,
    rechazo: null,
    decididoPor: null,
    decididoEn: null,
  };
  return {
    estado: {
      ...conMarcas(estado, aplicar(perfil, cambiosPerfil), { ...otras, [tipo]: nueva }, borrar),
      ...registroCambios,
    },
    perfil: cambiosPerfil,
    // La aprobada anterior o la suelta que se reemplaza, y la del otro vehículo con esta placa.
    borrar: [...(actual && ["aprobada", "en_revision"].includes(actual.estado) ? fotosDe(uid, actual) : []), ...descartadas],
    reutiliza: false,
  };
}

/**
 * Decisión sobre la tarjeta [tipo] en revisión, envío [envioId] (RF-40,
 * RF-41, CA-38). Vale la primera. Rechazar exige motivo y borra sus fotos;
 * no toca identidad, intentos, activación ni la otra tarjeta. Devuelve
 * `{cambios, decision, borrar, aviso}` (`aviso`: el tipo para `aviso`).
 */
function decidirTarjeta(estado, perfil, { uid, tipo, envioId, decision, motivo, por, visto = null, borrar = null }, ahora) {
  const tarjeta = TIPOS.includes(tipo) && estado && estado.tarjetas && estado.tarjetas[tipo];
  if (!tarjeta || tarjeta.estado !== "en_revision" || tarjeta.envioId !== envioId) throw fallo("ya_resuelto");
  exigirVisto(perfil, tipo, visto);
  if (decision === "aprobar") {
    return {
      cambios: conMarcas(estado, perfil, { [tipo]: aprobar(tarjeta, por, ahora, visto && loRevisado(perfil, tipo)) }, borrar),
      decision: decisionDe(envioId, tipo, tarjeta, decision, null, por, ahora),
      borrar: [],
      aviso: "identidad_tarjeta_aprobada",
    };
  }
  if (decision !== "rechazar") throw fallo("argumento");
  const rechazada = rechazar(tarjeta, motivo, por, ahora);
  return {
    cambios: conMarcas(estado, perfil, { [tipo]: rechazada }, borrar),
    decision: decisionDe(envioId, tipo, tarjeta, decision, rechazada.rechazo.motivo, por, ahora),
    borrar: fotosDe(uid, tarjeta),
    aviso: "identidad_tarjeta_rechazada",
  };
}

/**
 * Qué pasa con la tarjeta del registro (`registro.tarjeta`, en revisión con
 * `conRegistro`) cuando se decide ese registro, con las fotos
 * (`identidadDecidir`) o sin ellas (`registroDecidir`). [aprobado]: el
 * registro quedó aprobado en esta decisión; [rechazado]: quedó rechazado
 * (también "por los datos", D-29). No se llama en un rechazo de las fotos,
 * que deja el registro para el próximo envío.
 * - rechazado: la tarjeta, rechazada con el [motivo], y sus fotos a borrar;
 * - rechazado por la tarjeta ([porTarjeta]) y ya aprobada (se reutilizó al
 *   reenviar): también, o volvería igual en cada reenvío;
 * - aprobado con [tarjetaVista] = su `envioId`: aprobada (D-19);
 * - si no (panel 1.0.13 sin `tarjetaVista`, otro envío, o se validó la
 *   identidad sin aprobar el registro): sigue en revisión como suelta.
 * Devuelve `{cambios, decision, borrar}` (`decision` null si no se decide), o null.
 */
function porDecisionDeRegistro(estado, perfil, { uid, aprobado = false, rechazado = false, porTarjeta = false, tarjetaVista = null, visto = null, motivo, por, borrar = null }, ahora) {
  const tipo = estado && estado.registro && estado.registro.tarjeta;
  const tarjeta = TIPOS.includes(tipo) && estado.tarjetas && estado.tarjetas[tipo];
  const aprobadaMala = !!tarjeta && rechazado && porTarjeta && tarjeta.estado === "aprobada";
  if (!aprobadaMala && (!tarjeta || tarjeta.estado !== "en_revision" || tarjeta.conRegistro !== true)) return null;
  const envioId = tarjeta.envioId;
  if (rechazado) {
    const rechazada = rechazar(tarjeta, motivo, por, ahora);
    return {
      cambios: conMarcas(estado, perfil, { [tipo]: rechazada }, borrar),
      decision: decisionDe(envioId, tipo, tarjeta, "rechazar", rechazada.rechazo.motivo, por, ahora),
      borrar: fotosDe(uid, tarjeta),
    };
  }
  if (aprobado && tarjetaVista === envioId) {
    return {
      cambios: conMarcas(estado, perfil, { [tipo]: aprobar(tarjeta, por, ahora, visto && loRevisado(perfil, tipo)) }, borrar),
      decision: decisionDe(envioId, tipo, tarjeta, "aprobar", null, por, ahora),
      borrar: [],
    };
  }
  return { cambios: conMarcas(estado, perfil, { [tipo]: { ...tarjeta, conRegistro: false } }, borrar), decision: null, borrar: [] };
}

/**
 * Pérdidas por un cambio del perfil hecho por otro camino (D-31: versión
 * vieja o app modificada). Una aprobada de tipo `t` se pierde si se borra
 * `vehiculos.{t}`, si su placa cambia a otra que no es la aprobada o, con
 * `t` en uso, si la placa de la raíz cambia a otra. Una en revisión solo se
 * descarta si se borra su vehículo. Con la misma placa pero otra foto u otro
 * modelo que los revisados (`vehiculo` de la tarjeta), la aprobada vuelve a
 * revisión con sus mismas fotos (suelta, o con su registro si está por
 * decidir): lo aprobado fue el conjunto.
 * Comparar con lo guardado y no con [antes] hace que un evento repetido no
 * la devuelva otra vez. [estado]: `conductores_estado/{uid}`.
 * Devuelve `{cambios, borrar, revisar}` (`revisar`: las que dejaron de estar
 * aprobadas por eso) o null. La marca sin pérdidas la recalcula quien llama
 * con `tarjetaEnUso`.
 */
function perdidasPorPerfil(antes, despues, estado, { uid, borrar = null } = {}, ahora = null) {
  const tarjetas = estado && estado.tarjetas;
  if (!tarjetas || !despues) return null;
  const parche = {};
  const fotos = [];
  const revisar = [];
  const raizAntes = normalizarPlaca(antes && antes.placa);
  const raizDespues = normalizarPlaca(despues.placa);
  for (const t of TIPOS) {
    const tarjeta = tarjetas[t];
    if (!tarjeta || !["aprobada", "en_revision"].includes(tarjeta.estado)) continue;
    const borrado = tieneVehiculo(antes, t) && !tieneVehiculo(despues, t);
    let pierde = borrado;
    if (!pierde && tarjeta.estado === "aprobada") {
      const aprobadaPlaca = normalizarPlaca(tarjeta.placa);
      const placa = placaDe(despues, t);
      const enUso = (minusculas(despues.tipoVehiculo) ?? t) === t;
      pierde = (placa !== placaDe(antes, t) && placa !== aprobadaPlaca) ||
        (enUso && raizDespues !== raizAntes && raizDespues !== aprobadaPlaca);
    }
    if (!pierde) {
      const vehiculo = loRevisado(despues, t);
      if (!cambioVehiculo(tarjeta.vehiculo || loRevisado(antes, t), vehiculo)) continue;
      if (tarjeta.estado === "aprobada") {
        parche[t] = {
          ...tarjeta, vehiculo, estado: "en_revision", enviadoEn: ahora, cambioVehiculo: true,
          // La de un registro por decidir sigue con él: se revisan juntos.
          conRegistro: estado.activadoEn == null && !!estado.registro && estado.registro.pendiente === true && estado.registro.tarjeta === t,
          decididoPor: null, decididoEn: null,
        };
        revisar.push(t);
      } else {
        parche[t] = { ...tarjeta, vehiculo };
      }
      continue;
    }
    parche[t] = null;
    fotos.push(...fotosDe(uid, tarjeta));
  }
  if (!Object.keys(parche).length) return null;
  return { cambios: conMarcas(estado, despues, parche, borrar), borrar: fotos, revisar };
}

/**
 * Archivos de `tarjetas/` que se borran (D-25, RF-39): sin el metadato
 * `registrado` y creados hace más de 1 h. [archivos]: los de
 * `bucket.getFiles` (`name`, `metadata.timeCreated`, `metadata.metadata`).
 * Sin fecha legible no se borra. Quien llama descarta las que [enUso] diga:
 * la marca se pierde si falla un reintento de un envío que sí quedó.
 */
function huerfanas(archivos, ahora) {
  return (archivos || [])
    .filter((f) => {
      const meta = (f && f.metadata) || {};
      const creado = Date.parse(meta.timeCreated);
      return typeof f.name === "string" && f.name.startsWith("tarjetas/") &&
        !(meta.metadata && meta.metadata.registrado != null) &&
        Number.isFinite(creado) && creado + UNA_HORA < ahora;
    })
    .map((f) => f.name);
}

/** ¿[ruta] es una foto de alguna tarjeta guardada en [estado]? */
const enUso = (estado, ruta) =>
  TIPOS.some((t) => {
    const tarjeta = estado && estado.tarjetas && estado.tarjetas[t];
    return !!tarjeta && (tarjeta.frente === ruta || tarjeta.reverso === ruta);
  });

/**
 * ¿Al aprobar el registro falta la tarjeta? (decisiones del 2026-12-23): la
 * del registro (`registro.tarjeta` en [antes]) no quedó aprobada, p. ej.
 * desde el panel de la 1.0.13 sin `tarjetaVista`, o la exigencia de [config]
 * está encendida y no tiene la marca. [despues]: el estado tras la decisión.
 */
function faltaTarjeta(config, antes, despues) {
  const tipo = antes && antes.registro && antes.registro.tarjeta;
  const tarjeta = TIPOS.includes(tipo) && despues && despues.tarjetas && despues.tarjetas[tipo];
  const pendiente = TIPOS.includes(tipo) && !(tarjeta && tarjeta.estado === "aprobada");
  const exige = !!config && config.exigirTarjeta === true && !(despues && despues.tarjetaEnUso === true);
  return pendiente || exige;
}

/** Avisos al usuario (D-30, RF-25): sin rutas, placas ni motivo. */
function aviso(tipo, { activado = true } = {}) {
  switch (tipo) {
    case "identidad_tarjeta_aprobada":
      if (!activado) {
        return { title: "Tarjeta de propiedad aprobada", body: "Para conducir, falta aprobar tu registro de conductor. Abre Ride para ver su estado." };
      }
      return { title: "Tarjeta de propiedad aprobada", body: "Tu vehículo quedó aprobado en Ride." };
    case "identidad_tarjeta_rechazada":
      return { title: "Revisa tu tarjeta de propiedad", body: "Abre Ride para ver qué corregir." };
    default:
      throw fallo("argumento");
  }
}

module.exports = {
  exigirVisto,
  TIPOS,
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
  enUso,
  faltaTarjeta,
  aviso,
};
