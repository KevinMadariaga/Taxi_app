// Recordatorios a quien dejó un registro a medias: el perfil de cliente, el
// formulario "Ser conductor" o las fotos de su cara después de enviarlo.
// Tres como máximo de cada uno, de día. Lo llama `tareasCada30Min`. Cuántos
// lleva queda en `usuarios/{uid}.recordatorios.{cual}` = {n, en}.

const { FieldValue } = require("firebase-admin/firestore");
const { diaYHoraColombia } = require("./estadisticas");
const { rolDe } = require("./usuarios");
const { ms } = require("./condicion_conductor");
const { buildFcmMessage } = require("./notificaciones");

const HORA = 60 * 60 * 1000;

/** Horas (Colombia) en que se revisa: de día y sin releer las cuentas cada media hora. */
const HORAS = ["09", "13", "17"];

/** Espera desde que lo dejó y, después, desde el recordatorio anterior. */
const ESPERAS = [HORA, 20 * HORA, 68 * HORA];

const TEXTOS = {
  perfil: {
    type: "completar_perfil",
    title: "Completa tu registro",
    body: "Te falta poco para empezar a usar Ride. Termina tu perfil y pide tu primer viaje.",
  },
  conductor: {
    type: "completar_conductor",
    title: "Termina tu registro de conductor",
    body: "Te faltan los datos y las fotos de tu vehículo. Complétalos para empezar a conducir con Ride.",
  },
  fotos: {
    type: "completar_fotos",
    title: "Te falta validar tu identidad",
    body: "Ya enviaste tu vehículo. Toma las 3 fotos de tu cara para que podamos revisar tu registro.",
  },
};

/** ¿Toca revisar en esta pasada de la tarea? Una vez en cada hora de [HORAS]. */
const tocaRevisar = (ahora) =>
  HORAS.includes(diaYHoraColombia(ahora).hora) && new Date(ahora).getUTCMinutes() < 30;

/** ¿Toca otro recordatorio? [previo]: {n, en}; [desde]: cuándo lo dejó a medias (sin fecha, hace mucho). */
function toca(previo, desde, ahora) {
  const n = (previo && previo.n) || 0;
  if (n >= ESPERAS.length) return false;
  return ahora - ((n === 0 ? ms(desde) : ms(previo.en)) ?? 0) >= ESPERAS[n];
}

/** Se le puede escribir: `promos: false` si apagó "Promociones y novedades". */
const recibe = (p) => !!p && !!p.fcmToken && p.deshabilitado !== true && p.promos !== false;

/** Cuenta de cliente creada sin terminar su perfil. */
const perfilAMedias = (p) => recibe(p) && p.isProfileComplete === false && ["", "cliente"].includes(rolDe(p));

/** Abrió "Ser conductor" (`registroConductorIniciadoAt`) y no lo envió. */
const conductorAMedias = (p) =>
  recibe(p) && p.registroConductorIniciadoAt != null && p.solicitudConductor !== true && rolDe(p) !== "conductor";

/**
 * Envió "Ser conductor" y nunca las fotos de su cara. No mira
 * `registro.pendiente`: sin la identidad validada siempre es false.
 */
const faltanFotos = (estado) =>
  !!estado && !!estado.registro && estado.registro.enviadoEn != null && estado.registro.rechazo == null &&
  estado.activadoEn == null && ["", "sin_validar"].includes(estado.identidad ?? "");

/**
 * Busca los registros a medias y envía los recordatorios que tocan con
 * [enviar] (lista de mensajes FCM). Devuelve cuántos.
 */
async function enviarRecordatorios(db, enviar, ahora = Date.now()) {
  const usuarios = db.collection("usuarios");
  // ponytail: relee todos los perfiles a medias 3 veces al día; con miles, filtrar por fecha de creación.
  const [perfiles, iniciados, registros] = await Promise.all([
    usuarios.where("isProfileComplete", "==", false).get(),
    usuarios.where("registroConductorIniciadoAt", ">", new Date(0)).get(),
    db.collection("conductores_estado").where("registro.enviadoEn", ">", new Date(0)).get(),
  ]);
  const sinFotos = registros.docs.filter((d) => faltanFotos(d.data()));
  const suyos = sinFotos.length ? await db.getAll(...sinFotos.map((d) => usuarios.doc(d.id))) : [];

  const pendientes = [
    ...perfiles.docs.filter((d) => perfilAMedias(d.data())).map((d) => ["perfil", d, d.get("createdAt") ?? d.get("fechaRegistro")]),
    ...iniciados.docs.filter((d) => conductorAMedias(d.data())).map((d) => ["conductor", d, d.get("registroConductorIniciadoAt")]),
    ...suyos.map((d, i) => ["fotos", d, sinFotos[i].get("registro.enviadoEn")]).filter(([, d]) => recibe(d.data())),
  ].filter(([cual, d, desde]) => toca(d.get(`recordatorios.${cual}`), desde, ahora));

  // Por tandas (`sendEach` acepta 500) y cada una se envía al anotarla: si la
  // función se queda sin tiempo, las demás salen en la siguiente revisión.
  let enviados = 0;
  for (let i = 0; i < pendientes.length; i += 500) {
    const mensajes = (await Promise.all(pendientes.slice(i, i + 500).map(async ([cual, doc]) => {
      // Se anota antes de enviar: si algo falla, mejor uno de menos que repetirlo.
      try {
        await doc.ref.update({
          [`recordatorios.${cual}`]: { n: (doc.get(`recordatorios.${cual}.n`) || 0) + 1, en: FieldValue.serverTimestamp() },
        });
      } catch (e) {
        console.error(`❌ Recordatorio (${cual}) de ${doc.id}: ${e.message}`);
        return null;
      }
      return buildFcmMessage({ token: doc.get("fcmToken"), ...TEXTOS[cual], entidad: doc.id });
    }))).filter(Boolean);
    if (mensajes.length) await enviar(mensajes);
    enviados += mensajes.length;
  }
  // Los que ya enviaron el formulario no se vuelven a leer.
  await Promise.all(iniciados.docs
    .filter((d) => d.get("solicitudConductor") === true || rolDe(d.data()) === "conductor")
    .map((d) => d.ref.update({ registroConductorIniciadoAt: FieldValue.delete() }).catch(() => null)));
  return enviados;
}

module.exports = { TEXTOS, recibe, tocaRevisar, toca, perfilAMedias, conductorAMedias, faltanFotos, enviarRecordatorios };
