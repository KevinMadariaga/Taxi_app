// Correr: cd functions && node --test

const test = require("node:test");
const assert = require("node:assert/strict");

const {
  autorizar,
  enviar,
  decidir,
  desbloquear,
  cambioDeFoto,
  retirarAutorizacion,
  cuentaEliminada,
  intentosRestantes,
  fotoDePerfil,
  rutaEnStorage,
  rutasEnvio,
  revisarCapturas,
  sobrantes,
  carpetasABorrar,
  rutaAprobada,
  urlDescarga,
  aviso,
  revisarEsConductor,
} = require("./identidad");
const { puedeRecibir } = require("./condicion_conductor");

const AHORA = 1000;
const AUT = { version: "v1", en: 1 };
const ENVIO = { id: "e1", enviadoEn: 500, capturas: ["c1", "c2", "c3"], referencia: "ref", fotoPerfil: "https://foto/nueva" };
const enRevision = (extra = {}) => ({ identidad: "en_revision", intentosUsados: 0, autorizacion: AUT, envio: ENVIO, ...extra });
const FOTO = { url: "https://aprobada/e1", path: "fotos_aprobadas/u1/e1.jpg" };
const codigo = (c) => (e) => e.codigo === c;

const rechazo = (estado, tipo, motivo = "No se ve bien la cara") =>
  decidir(estado, { envioId: "e1", decision: "rechazar", tipo, motivo, por: "admin1" }, AHORA);

test("autorizar guarda versión y hora (RF-8)", () => {
  assert.deepEqual(autorizar("v1", AHORA), { autorizacion: { version: "v1", en: AHORA } });
  assert.throws(() => autorizar(" ", AHORA), codigo("argumento"));
});

test("enviar deja en revisión con el envío (RF-13)", () => {
  const cambios = enviar({ autorizacion: AUT }, { envioId: "e1", capturas: ENVIO.capturas, referencia: "ref", fotoPerfil: ENVIO.fotoPerfil }, 500);
  assert.deepEqual(cambios, { identidad: "en_revision", envio: ENVIO });
});

test("enviar sin autorización o bloqueado → error (RF-9, RF-21)", () => {
  const datos = { envioId: "e1", capturas: [], referencia: "r", fotoPerfil: "f" };
  assert.throws(() => enviar(null, datos, AHORA), codigo("sin_autorizacion"));
  assert.throws(() => enviar({ identidad: "rechazada" }, datos, AHORA), codigo("sin_autorizacion"));
  assert.throws(() => enviar({ identidad: "bloqueada", intentosUsados: 3, autorizacion: AUT }, datos, AHORA), codigo("bloqueada"));
  assert.throws(() => enviar({ identidad: "validada", autorizacion: AUT }, datos, AHORA), codigo("ya_validada"));
});

test("enviar dos veces deja un solo envío (RF-24)", () => {
  const datos = { envioId: "e1", capturas: [], referencia: "r", fotoPerfil: "f" };
  assert.equal(enviar(enRevision(), datos, AHORA), null);
  assert.throws(() => enviar(enRevision(), { ...datos, envioId: "e2" }, AHORA), codigo("en_revision"));
});

test("tras un rechazo puede enviar de nuevo", () => {
  const cambios = enviar({ identidad: "rechazada", intentosUsados: 2, autorizacion: AUT }, { envioId: "e2", capturas: [], referencia: "r", fotoPerfil: "f" }, AHORA);
  assert.equal(cambios.identidad, "en_revision");
  assert.equal(cambios.envio.id, "e2");
});

test("aprobar → validada, activadoEn, foto aprobada y ciclo nuevo (RF-18)", () => {
  const r = decidir(enRevision({ intentosUsados: 2 }), { envioId: "e1", decision: "aprobar", foto: FOTO, por: "admin1" }, AHORA);
  assert.deepEqual(r.cambios, {
    identidad: "validada",
    envio: null,
    intentosUsados: 0,
    ultimoRechazo: null,
    activadoEn: AHORA,
    fotoAprobadaUrl: FOTO.url,
    fotoAprobadaPath: FOTO.path,
    fotoPerfilAprobada: ENVIO.fotoPerfil,
    deshabilitado: false,
    pausadoHasta: null,
  });
  assert.deepEqual(r.decision, { envioId: "e1", decision: "aprobar", tipo: null, motivo: null, por: "admin1", en: AHORA });
});

test("aprobar de nuevo conserva la primera activación", () => {
  const r = decidir(enRevision({ activadoEn: 7 }), { envioId: "e1", decision: "aprobar", foto: FOTO, por: "a" }, AHORA);
  assert.equal(r.cambios.activadoEn, 7);
});

test("aprobar sin la foto copiada → error", () => {
  assert.throws(() => decidir(enRevision(), { envioId: "e1", decision: "aprobar", por: "a" }, AHORA), codigo("argumento"));
});

test("rechazo por fotos gasta un intento (RF-19)", () => {
  const r = rechazo(enRevision(), "fotos");
  assert.equal(r.cambios.identidad, "rechazada");
  assert.equal(r.cambios.intentosUsados, 1);
  assert.equal(r.cambios.envio, null);
  assert.deepEqual(r.cambios.ultimoRechazo, { tipo: "fotos", motivo: "No se ve bien la cara", en: AHORA });
  assert.deepEqual(r.decision, { envioId: "e1", decision: "rechazar", tipo: "fotos", motivo: "No se ve bien la cara", por: "admin1", en: AHORA });
  assert.equal(intentosRestantes({ ...enRevision(), ...r.cambios }), 2);
});

test("rechazo por placa no gasta intento ni activa (CA-11)", () => {
  const r = rechazo(enRevision({ intentosUsados: 2 }), "datos", "La placa no coincide");
  assert.equal(r.cambios.identidad, "rechazada");
  assert.equal(r.cambios.intentosUsados, 2);
  assert.equal(r.cambios.activadoEn, undefined);
});

test("tercer rechazo por fotos → bloqueada (RF-21)", () => {
  const r = rechazo(enRevision({ intentosUsados: 2 }), "fotos");
  assert.equal(r.cambios.identidad, "bloqueada");
  assert.equal(r.cambios.intentosUsados, 3);
  assert.equal(intentosRestantes(r.cambios), 0);
});

test("rechazar sin motivo o sin tipo → error (CA-10)", () => {
  assert.throws(() => rechazo(enRevision(), "fotos", "  "), codigo("argumento"));
  assert.throws(() => rechazo(enRevision(), "otro"), codigo("argumento"));
});

test("decidir un envío que ya no está en revisión → ya se resolvió (RF-24)", () => {
  const ap = { envioId: "e1", decision: "aprobar", foto: FOTO, por: "a" };
  assert.throws(() => decidir({ identidad: "rechazada", envio: null }, ap, AHORA), codigo("ya_resuelto"));
  assert.throws(() => decidir(enRevision({ envio: { ...ENVIO, id: "e2" } }), ap, AHORA), codigo("ya_resuelto"));
  assert.throws(() => decidir(null, ap, AHORA), codigo("ya_resuelto"));
});

test("desbloquear → sin validar con 3 intentos, sin aprobar (RF-22)", () => {
  const cambios = desbloquear({ identidad: "bloqueada", intentosUsados: 3 });
  assert.deepEqual(cambios, { identidad: "sin_validar", intentosUsados: 0 });
  assert.equal(intentosRestantes(cambios), 3);
  assert.throws(() => desbloquear({ identidad: "rechazada", intentosUsados: 1 }), codigo("no_bloqueada"));
});

test("cambio de foto desde validada → sin validar con 3 intentos (RF-26, RF-32)", () => {
  const validada = { identidad: "validada", intentosUsados: 0, fotoPerfilAprobada: "https://foto/a" };
  assert.deepEqual(cambioDeFoto(validada, "https://foto/b"), { identidad: "sin_validar", intentosUsados: 0 });
  assert.equal(cambioDeFoto(validada, "https://foto/a"), null);
});

test("cambio de foto con 2 rechazos → 1 intento (CA-14)", () => {
  const estado = { identidad: "rechazada", intentosUsados: 2 };
  const cambios = cambioDeFoto(estado, "https://foto/b");
  assert.equal(intentosRestantes({ ...estado, ...cambios }), 1);
});

test("cambio de foto estando bloqueada → sigue bloqueada (RF-32)", () => {
  assert.equal(cambioDeFoto({ identidad: "bloqueada", intentosUsados: 3 }, "https://foto/b"), null);
});

test("cambio de foto en revisión descarta el envío, sin gastar intento (RF-31)", () => {
  assert.deepEqual(cambioDeFoto(enRevision({ intentosUsados: 1 }), "https://otra"), { identidad: "sin_validar", envio: null });
  assert.equal(cambioDeFoto(enRevision(), ENVIO.fotoPerfil), null);
});

test("cambio de foto de quien nunca fue conductor no hace nada", () => {
  assert.equal(cambioDeFoto(null, "https://foto/b"), null);
});

test("retirar con 2 rechazos → 1 intento y sin envío (RF-37)", () => {
  const estado = enRevision({ intentosUsados: 2 });
  const cambios = retirarAutorizacion(estado);
  assert.deepEqual(cambios, { autorizacion: null, envio: null, identidad: "sin_validar" });
  assert.equal(intentosRestantes({ ...estado, ...cambios }), 1);
});

test("retirar estando validada deja sin validar; bloqueada sigue bloqueada (RF-37)", () => {
  assert.equal(retirarAutorizacion({ identidad: "validada", autorizacion: AUT }).identidad, "sin_validar");
  assert.equal(retirarAutorizacion({ identidad: "bloqueada", intentosUsados: 3, autorizacion: AUT }).identidad, undefined);
});

test("cuenta eliminada: como retirar y además sin foto aprobada (RF-37, RF-38)", () => {
  const cambios = cuentaEliminada({ identidad: "validada", autorizacion: AUT, fotoAprobadaUrl: "u", fotoAprobadaPath: "p" });
  assert.deepEqual(cambios, {
    autorizacion: null,
    envio: null,
    identidad: "sin_validar",
    fotoAprobadaUrl: null,
    fotoAprobadaPath: null,
    fotoPerfilAprobada: null,
  });
});

// --- 002-T3: lo que rodea a las transiciones (Storage, avisos, copias) ---

test("aprobar copia deshabilitado y la pausa: un deshabilitado o en pausa no queda recibiendo (001-T5)", () => {
  const ap = (perfil, sancion) =>
    decidir(enRevision(), { envioId: "e1", decision: "aprobar", foto: FOTO, por: "a", perfil, sancion }, AHORA).cambios;
  const deshabilitado = ap({ foto: ENVIO.fotoPerfil, deshabilitado: true }, null);
  assert.equal(deshabilitado.deshabilitado, true);
  assert.equal(puedeRecibir({ ...enRevision(), ...deshabilitado }, AHORA), false);

  const enPausa = ap({ foto: ENVIO.fotoPerfil }, { bloqueadoHasta: AHORA + 60000 });
  assert.equal(enPausa.pausadoHasta, AHORA + 60000);
  assert.equal(puedeRecibir({ ...enRevision(), ...enPausa }, AHORA), false);

  const libre = ap({ foto: ENVIO.fotoPerfil }, { bloqueadoHasta: AHORA - 1 });
  assert.equal(puedeRecibir({ ...enRevision(), ...libre }, AHORA), true);
});

test("aprobar si la foto de perfil ya no es la enviada → error (RF-31)", () => {
  assert.throws(
    () => decidir(enRevision(), { envioId: "e1", decision: "aprobar", foto: FOTO, por: "a", perfil: { foto: "https://otra" } }, AHORA),
    codigo("foto_cambio"),
  );
});

test("envioId con barras o puntos → error (no sale de su carpeta)", () => {
  const datos = (envioId) => ({ envioId, capturas: [], referencia: "r", fotoPerfil: "f" });
  for (const id of ["../x", "a/b", "..", "x".repeat(65)]) {
    assert.throws(() => enviar({ autorizacion: AUT }, datos(id), AHORA), codigo("argumento"), id);
  }
});

test("foto de perfil: foto, fotoUrl o photoUrl", () => {
  assert.equal(fotoDePerfil({ fotoUrl: " https://x " }), "https://x");
  assert.equal(fotoDePerfil({}), null);
  assert.equal(fotoDePerfil(null), null);
});

test("solo se compara una foto de perfil subida a su propia carpeta (RF-10)", () => {
  const url = (ruta) => `https://firebasestorage.googleapis.com/v0/b/b.appspot.com/o/${encodeURIComponent(ruta)}?alt=media&token=t`;
  assert.equal(rutaEnStorage(url("usuarios/u1/profile_1.webp"), "u1"), "usuarios/u1/profile_1.webp");
  assert.equal(rutaEnStorage(url("usuarios/u2/profile_1.webp"), "u1"), null);
  assert.equal(rutaEnStorage(url("usuarios/u1/../u2/p.webp"), "u1"), null);
  assert.equal(rutaEnStorage("https://lh3.googleusercontent.com/a/foto", "u1"), null);
  assert.equal(rutaEnStorage(null, "u1"), null);
});

test("un envío sin las 3 capturas se rechaza (RF-13, CA-24)", () => {
  const r = rutasEnvio("u1", "e1");
  assert.deepEqual(r.capturas, ["validaciones/u1/e1/1.jpg", "validaciones/u1/e1/2.jpg", "validaciones/u1/e1/3.jpg"]);
  assert.equal(r.referencia, "validaciones/u1/e1/referencia.jpg");
  assert.throws(() => revisarCapturas(r.capturas, r.capturas.slice(0, 2)), codigo("incompleto"));
  assert.throws(() => revisarCapturas(r.capturas, []), codigo("incompleto"));
  assert.doesNotThrow(() => revisarCapturas(r.capturas, [...r.capturas, "validaciones/u1/e1/referencia.jpg"]));
});

test("al enviar se borran las carpetas de envíos sin terminar, no la del envío", () => {
  const nombres = ["validaciones/u1/e0/1.jpg", "validaciones/u1/e1/1.jpg", "validaciones/u1/e10/2.jpg", "validaciones/u1/e1/referencia.jpg"];
  assert.deepEqual(sobrantes("u1", "e1", nombres), ["validaciones/u1/e0/1.jpg", "validaciones/u1/e10/2.jpg"]);
});

test("qué se borra de Storage al decidir, al retirar, al cambiar la foto y al eliminar la cuenta (RF-37, RF-38)", () => {
  assert.deepEqual(carpetasABorrar("u1"), ["validaciones/u1/"]);
  const conFoto = carpetasABorrar("u1", { conFotoAprobada: true });
  assert.deepEqual(conFoto, ["validaciones/u1/", "fotos_aprobadas/u1/"]);
  // Con la barra final, "u1" no arrastra las carpetas de "u10".
  assert.ok(conFoto.every((c) => c.endsWith("/u1/")));
  assert.throws(() => carpetasABorrar(""), codigo("argumento"));
  assert.throws(() => carpetasABorrar("../u1", { conFotoAprobada: true }), codigo("argumento"));
});

test("foto aprobada: ruta por envío y URL de descarga con token", () => {
  assert.equal(rutaAprobada("u1", "e1"), "fotos_aprobadas/u1/e1.jpg");
  assert.equal(
    urlDescarga("b.appspot.com", "fotos_aprobadas/u1/e1.jpg", "tok"),
    "https://firebasestorage.googleapis.com/v0/b/b.appspot.com/o/fotos_aprobadas%2Fu1%2Fe1.jpg?alt=media&token=tok",
  );
});

test("los avisos no llevan capturas, rutas ni enlaces (RF-39, CA-17)", () => {
  const tipos = ["identidad_por_revisar", "identidad_aprobada", "identidad_rechazada", "identidad_desbloqueada"];
  for (const tipo of tipos) {
    const a = aviso(tipo, { nombre: "Ana", intentosRestantes: 1 });
    assert.ok(a.title && a.body, tipo);
    for (const t of [a.title, a.body]) {
      assert.ok(!t.includes("validaciones/") && !t.includes("fotos_aprobadas") && !/https?:|www\./.test(t), `${tipo}: ${t}`);
    }
  }
  assert.equal(aviso("identidad_por_revisar", { nombre: "Ana" }).title, "Nuevo conductor por validar");
  assert.match(aviso("identidad_rechazada", { intentosRestantes: 1 }).body, /1 intento\b/);
  assert.match(aviso("identidad_rechazada", { intentosRestantes: 2 }).body, /2 intentos/);
  assert.match(aviso("identidad_rechazada", { intentosRestantes: 0 }).body, /soporte/);
  assert.throws(() => aviso("otro", {}), codigo("argumento"));
});

test("aprobada en la fase previa: ya puede aceptar; después, el texto de hoy (002 RF-18, RF-47)", () => {
  assert.deepEqual(aviso("identidad_aprobada", { previa: true }), {
    title: "Identidad validada",
    body: "Un administrador aprobó tus fotos. Ya puedes aceptar solicitudes.",
  });
  assert.deepEqual(aviso("identidad_aprobada", {}), { title: "Identidad validada", body: "Ya puedes recibir solicitudes en Ride." });
  assert.deepEqual(aviso("identidad_aprobada", { previa: false }), aviso("identidad_aprobada"));
});

test("ningún aviso habla de membresía, comisión, saldo ni pagos (002 RF-47)", () => {
  const tipos = ["identidad_por_revisar", "identidad_aprobada", "identidad_rechazada", "identidad_desbloqueada"];
  for (const tipo of tipos) {
    for (const datos of [{ previa: true, intentosRestantes: 0 }, { previa: false, intentosRestantes: 2 }]) {
      const a = aviso(tipo, { nombre: "Ana", ...datos });
      for (const t of [a.title, a.body]) {
        assert.ok(!/membres|comisi|saldo|pago|recarga|cr[eé]dito|punto|moneda|premium|desbloquea/i.test(t), `${tipo}: ${t}`);
      }
    }
  }
});

test("solo una cuenta de conductor envía o autoriza su identidad", () => {
  for (const perfil of [{ rol: "conductor" }, { role: "Conductor" }, { tipoUsuario: "conductor" }, { rol: "conductor", tipoUsuario: "cliente" }]) {
    assert.doesNotThrow(() => revisarEsConductor(perfil), JSON.stringify(perfil));
  }
  for (const perfil of [null, {}, { rol: "cliente" }, { rol: "admin" }, { rol: "cliente", tipoUsuario: "conductor" }]) {
    assert.throws(() => revisarEsConductor(perfil), codigo("no_conductor"), JSON.stringify(perfil));
  }
});
