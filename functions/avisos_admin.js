// Avisos a los administradores por las solicitudes de los clientes: una nueva
// y una que nadie acepta. Solo textos y condiciones; los envíos, en `index.js`.

/** Desde aquí se avisa que nadie la acepta: igual que `LiveTrip.longSearch` en la app. */
const SIN_ACEPTAR_MS = 3 * 60 * 1000;

const texto = (v) => (typeof v === "string" ? v.trim() : "");
const objeto = (v) => (v && typeof v === "object" ? v : {});
const lugar = (v) => texto(objeto(v).title) || texto(objeto(v).address) || texto(objeto(v).direccion);

/** " · $7.000"; vacío sin valor. */
function valor(data) {
  const t = objeto(data.tarifa);
  const n = Math.round(Number(t.total ?? t.propuestaCliente ?? data.precio));
  return n > 0 ? ` · $${String(n).replace(/\B(?=(\d{3})+$)/g, ".")}` : "";
}

const cliente = (data) => texto(objeto(data.cliente).nombre) || "Un cliente";

/** "Nueva solicitud · $7.000" / "Laura Pérez pide moto. Parque 29 de Mayo a Hospital." */
function avisoSolicitud(data) {
  const vehiculo = texto(data.tipoVehiculo).toLowerCase() === "moto" ? "moto" : "carro";
  const ruta = [lugar(data.origen) || lugar(objeto(data.cliente).ubicacion), lugar(data.destino)].filter(Boolean).join(" a ");
  return {
    title: `Nueva solicitud${valor(data)}`,
    body: `${cliente(data)} pide ${vehiculo}.${ruta ? ` ${ruta}.` : ""}`,
  };
}

/** "Nadie la ha aceptado · $6.000" / "Diana Pallares busca hace 3 min." */
const avisoSinAceptar = (data, esperaMs) => ({
  title: `Nadie la ha aceptado${valor(data)}`,
  body: `${cliente(data)} busca hace ${Math.floor(esperaMs / 60000)} min.`,
});

/**
 * Tokens de los administradores: `administradores` (viejo) y `usuarios` con
 * rol admin, como `{id, data}`. Con [soloSiQuiere], sin los que dejaron solo
 * las que nadie acepta (`usuarios/{uid}.avisarSolicitudes: false`), estén en
 * la colección que estén.
 */
function tokensDeAdministradores(viejos, usuarios, { soloSiQuiere = false } = {}) {
  const callados = new Set(
    soloSiQuiere ? usuarios.filter((u) => u.data.avisarSolicitudes === false).flatMap((u) => [u.id, u.data.fcmToken]) : [],
  );
  const tokens = [...viejos, ...usuarios]
    .filter((a) => a.data.fcmToken && !callados.has(a.id) && !callados.has(a.data.fcmToken))
    .map((a) => a.data.fcmToken);
  return [...new Set(tokens)];
}

module.exports = { SIN_ACEPTAR_MS, avisoSolicitud, avisoSinAceptar, tokensDeAdministradores };
