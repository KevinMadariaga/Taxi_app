const test = require("node:test");
const assert = require("node:assert/strict");
const { avisoSolicitud, avisoSinAceptar, tokensDeAdministradores } = require("./avisos_admin");

test("solicitud nueva: quién, qué vehículo, de dónde a dónde y por cuánto", () => {
  assert.deepEqual(
    avisoSolicitud({
      cliente: { nombre: "Laura Pérez" },
      tipoVehiculo: "Moto",
      tarifa: { total: 7000 },
      origen: { address: "Parque 29 de Mayo" },
      destino: { direccion: "Hospital" },
    }),
    { title: "Nueva solicitud · $7.000", body: "Laura Pérez pide moto. Parque 29 de Mayo a Hospital." },
  );
  // Sin datos no dice "undefined" ni "$NaN".
  assert.deepEqual(avisoSolicitud({}), { title: "Nueva solicitud", body: "Un cliente pide carro." });
  assert.equal(avisoSolicitud({ tarifa: { total: 1250000 } }).title, "Nueva solicitud · $1.250.000");
});

test("nadie la acepta: cuánto lleva buscando", () => {
  assert.deepEqual(avisoSinAceptar({ cliente: { nombre: "Diana" }, tarifa: { propuestaCliente: 6000 } }, 4.5 * 60000), {
    title: "Nadie la ha aceptado · $6.000",
    body: "Diana busca hace 4 min.",
  });
});

test("el que apagó las solicitudes solo sale de ese aviso, también por su token viejo", () => {
  const viejos = [{ id: "a", data: { fcmToken: "viejo-a" } }, { id: "b", data: { fcmToken: "b" } }, { id: "z", data: {} }];
  const usuarios = [
    { id: "a", data: { fcmToken: "a", avisarSolicitudes: false } },
    { id: "b", data: { fcmToken: "b", avisarSolicitudes: true } },
    { id: "c", data: { fcmToken: "c" } },
  ];
  assert.deepEqual(tokensDeAdministradores(viejos, usuarios), ["viejo-a", "b", "a", "c"]);
  assert.deepEqual(tokensDeAdministradores(viejos, usuarios, { soloSiQuiere: true }), ["b", "c"]);
});
