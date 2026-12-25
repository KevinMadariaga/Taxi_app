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
  revisarRolValidable,
  rolCuenta,
} = require("./identidad");
const { puedeRecibir } = require("./condicion_conductor");

const AHORA = 1000;
const AUT = { version: "2026-12-24", en: 1 };
const ENVIO = { id: "e1", enviadoEn: 500, capturas: ["c1", "c2", "c3"], referencia: "ref", fotoPerfil: "https://foto/nueva" };
const enRevision = (extra = {}) => ({ identidad: "en_revision", intentosUsados: 0, autorizacion: AUT, envio: ENVIO, ...extra });
const FOTO = { url: "https://aprobada/e1", path: "fotos_aprobadas/u1/e1.jpg" };
const codigo = (c) => (e) => e.codigo === c;

const rechazo = (estado, tipo, motivo = "No se ve bien la cara") =>
  decidir(estado, { envioId: "e1", decision: "rechazar", tipo, motivo, por: "admin1" }, AHORA);

test("autorizar guarda solo versión y hora, sin casilla de mayoría de edad (RF-8, RF-12, D-34)", () => {
  assert.deepEqual(autorizar("2026-12-24", AHORA), { autorizacion: { version: "2026-12-24", en: AHORA } });
  assert.throws(() => autorizar(" ", AHORA), codigo("argumento"));
});

test("enviar deja en revisión con el envío (RF-13)", () => {
  const cambios = enviar({ autorizacion: AUT }, { envioId: "e1", capturas: ENVIO.capturas, referencia: "ref", fotoPerfil: ENVIO.fotoPerfil, rol: "cliente" }, 500);
  assert.deepEqual(cambios, { identidad: "en_revision", envio: ENVIO, rolCuenta: "cliente" });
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
  const perfil = { foto: ENVIO.fotoPerfil, rol: "conductor", solicitudConductor: true, placa: "ABC123" };
  const r = decidir(enRevision({ intentosUsados: 2 }), { envioId: "e1", decision: "aprobar", foto: FOTO, por: "admin1", perfil }, AHORA);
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
    activadoEn: null,
    tarjetas: null,
    tarjetaEnUso: false,
    fotoAprobadaUrl: null,
    fotoAprobadaPath: null,
    fotoPerfilAprobada: null,
  });
});

// --- 002-T3: lo que rodea a las transiciones (Storage, avisos, copias) ---

test("aprobar copia deshabilitado y la pausa: un deshabilitado o en pausa no queda recibiendo (001-T5)", () => {
  const conductor = { rol: "conductor", solicitudConductor: true, placa: "ABC123" };
  const ap = (perfil, sancion) =>
    decidir(enRevision(), { envioId: "e1", decision: "aprobar", foto: FOTO, por: "a", perfil: { ...conductor, ...perfil }, sancion }, AHORA).cambios;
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
  assert.deepEqual(conFoto, ["validaciones/u1/", "fotos_aprobadas/u1/", "tarjetas/u1/"]);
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

// --- 004-T2: identidad del cliente, mayoría de edad y rol al decidir ---

test("cliente y conductor validan su identidad; un administrador no (RF-11)", () => {
  for (const [perfil, rol] of [
    [{ rol: "conductor" }, "conductor"],
    [{ role: "Conductor" }, "conductor"],
    [{ tipoUsuario: "conductor" }, "conductor"],
    [{ rol: "cliente" }, "cliente"],
    [{ tipoUsuario: "cliente" }, "cliente"],
    [{ rol: "cliente", tipoUsuario: "conductor" }, "cliente"],
  ]) {
    assert.equal(revisarRolValidable(perfil), rol, JSON.stringify(perfil));
  }
  for (const perfil of [null, {}, { rol: "admin" }, { rol: "administrador" }]) {
    assert.throws(() => revisarRolValidable(perfil), codigo("no_validable"), JSON.stringify(perfil));
  }
  assert.equal(rolCuenta({ rol: "cliente" }), "cliente");
});

const datosEnvio = (rol) => ({ envioId: "e1", capturas: [], referencia: "r", fotoPerfil: "f", rol });

test("enviar no mira la casilla: toda autorización vale con rol cliente y conductor (RF-12, CA-23, CA-31)", () => {
  const autorizaciones = [
    { version: "2026-12-21", en: 1 },
    { version: "2026-12-23", en: 1, mayorDeEdad: false },
    { version: "2026-12-23", en: 1, mayorDeEdad: true },
    { version: "2026-12-24", en: 1 },
  ];
  for (const autorizacion of autorizaciones) {
    for (const rol of ["cliente", "conductor"]) {
      const cambios = enviar({ autorizacion }, datosEnvio(rol), AHORA);
      assert.equal(cambios.identidad, "en_revision", `${JSON.stringify(autorizacion)} ${rol}`);
    }
  }
});

const REGISTRO = { solicitudConductor: true, placa: "ABC123" };
const aprobarCon = (perfil, extra = {}) =>
  decidir(enRevision(extra), { envioId: "e1", decision: "aprobar", foto: FOTO, por: "a", perfil: { foto: ENVIO.fotoPerfil, ...perfil } }, AHORA);

test("aprobar con rol conductor, 'Pidió ser conductor' y placa → validada y activada (RF-16, CA-26)", () => {
  const r = aprobarCon({ rol: "conductor", ...REGISTRO });
  assert.equal(r.cambios.identidad, "validada");
  assert.equal(r.cambios.activadoEn, AHORA);
  assert.equal(r.rol, "conductor");
  assert.equal(r.activado, true);
  const conVehiculo = aprobarCon({ rol: "conductor", solicitudConductor: true, vehiculos: { moto: { placa: "XYZ12A" } } });
  assert.equal(conVehiculo.activado, true);
});

test("aprobar sin registro, sin placa o con rol cliente → validada sin activar (RF-16, RF-20, CA-26)", () => {
  for (const perfil of [
    { rol: "conductor" },
    { rol: "conductor", solicitudConductor: true },
    { rol: "conductor", solicitudConductor: false, placa: "ABC123" },
    { rol: "cliente", ...REGISTRO },
    { rol: "cliente" },
  ]) {
    const r = aprobarCon(perfil);
    assert.equal(r.cambios.identidad, "validada", JSON.stringify(perfil));
    assert.equal("activadoEn" in r.cambios, false, JSON.stringify(perfil));
    assert.equal(r.activado, false);
    assert.equal(r.rol, perfil.rol);
  }
});

test("la misma cuenta envía con un rol y se decide con el otro: cuenta el rol al decidir (RF-15, CA-9)", () => {
  const comoCliente = enviar({ autorizacion: AUT }, datosEnvio("cliente"), 500);
  const estado = { ...comoCliente, intentosUsados: 0, autorizacion: AUT, envio: { ...comoCliente.envio, fotoPerfil: ENVIO.fotoPerfil } };
  const ap = (perfil) => decidir(estado, { envioId: "e1", decision: "aprobar", foto: FOTO, por: "a", perfil: { foto: ENVIO.fotoPerfil, ...perfil } }, AHORA);
  assert.deepEqual([ap({ rol: "conductor", ...REGISTRO }).rol, ap({ rol: "conductor", ...REGISTRO }).activado], ["conductor", true]);
  const conductorEnvia = { ...estado, rolCuenta: "conductor" };
  const r = decidir(conductorEnvia, { envioId: "e1", decision: "aprobar", foto: FOTO, por: "a", perfil: { foto: ENVIO.fotoPerfil, rol: "cliente", ...REGISTRO } }, AHORA);
  assert.deepEqual([r.rol, r.activado, r.cambios.identidad], ["cliente", false, "validada"]);
});

test("aprobar con la activación de antes la conserva con cualquier rol (RF-21)", () => {
  const r = aprobarCon({ rol: "cliente" }, { activadoEn: 7 });
  assert.equal(r.cambios.activadoEn, 7);
  assert.equal(r.activado, true);
});

test("aprobar deja el registro sin pendiente; sin registro no lo crea (D-7)", () => {
  const r = aprobarCon({ rol: "cliente", ...REGISTRO }, { registro: { pendiente: true, enviadoEn: 1 } });
  assert.deepEqual(r.cambios.registro, { pendiente: false });
  for (const perfil of [{ rol: "conductor", ...REGISTRO }, { rol: "cliente" }]) {
    assert.equal(aprobarCon(perfil, { registro: { pendiente: false } }).cambios.registro.pendiente, false);
    assert.equal("registro" in aprobarCon(perfil).cambios, false);
  }
});

test("rechazo 'por los datos' con el registro enviado, rol conductor y sin activar: rechaza también el registro (D-29, RF-16)", () => {
  const rechazar = (perfil, extra = {}, tipo = "datos") => decidir(
    enRevision(extra),
    { envioId: "e1", decision: "rechazar", tipo, motivo: " La placa no coincide ", por: "admin1", perfil },
    AHORA,
  );
  const r = rechazar({ rol: "conductor", ...REGISTRO });
  assert.equal(r.rechazaRegistro, true);
  assert.deepEqual(r.cambios.registro, {
    pendiente: false,
    rechazo: { motivo: "La placa no coincide", por: "admin1", en: AHORA },
    decididoPor: "admin1",
    decididoEn: AHORA,
  });
  assert.deepEqual(r.perfil, { solicitudConductor: false });
  // La identidad, como en la 002: rechazada sin gastar intento.
  assert.equal(r.cambios.identidad, "rechazada");
  assert.equal(r.cambios.intentosUsados, 0);
  for (const [perfil, extra, tipo] of [
    [{ rol: "conductor", ...REGISTRO }, {}, "fotos"],
    [{ rol: "conductor", ...REGISTRO }, { activadoEn: 7 }, "datos"],
    [{ rol: "cliente", ...REGISTRO }, {}, "datos"],
    [{ rol: "conductor", solicitudConductor: false, placa: "ABC123" }, {}, "datos"],
    [undefined, {}, "datos"],
  ]) {
    const otro = rechazar(perfil, extra, tipo);
    assert.equal(otro.rechazaRegistro, false, JSON.stringify([perfil, extra, tipo]));
    assert.equal("registro" in otro.cambios, false);
    assert.equal(otro.perfil, null);
  }
  // Aprobar nunca rechaza el registro.
  const ap = aprobarCon({ rol: "conductor", ...REGISTRO });
  assert.deepEqual([ap.rechazaRegistro, ap.perfil], [false, null]);
});

test("rechazar devuelve el rol al decidir y si sigue activado", () => {
  const r = decidir(enRevision({ activadoEn: 7 }), { envioId: "e1", decision: "rechazar", tipo: "fotos", motivo: "m", por: "a", perfil: { rol: "cliente" } }, AHORA);
  assert.equal(r.rol, "cliente");
  assert.equal(r.activado, true);
});

test("cambio de foto, retiro y cuenta eliminada sacan el registro pendiente (RF-33)", () => {
  const pendiente = { identidad: "validada", fotoPerfilAprobada: "https://foto/a", autorizacion: AUT, registro: { pendiente: true } };
  assert.deepEqual(cambioDeFoto(pendiente, "https://foto/b").registro, { pendiente: false });
  assert.deepEqual(retirarAutorizacion(pendiente).registro, { pendiente: false });
  assert.deepEqual(cuentaEliminada(pendiente).registro, { pendiente: false });
  // Sin registro pendiente no se escribe uno.
  assert.equal("registro" in cambioDeFoto({ ...pendiente, registro: undefined }, "https://foto/b"), false);
  assert.equal("registro" in retirarAutorizacion({ identidad: "validada" }), false);
  // La activación no se pierde (RF-21).
  assert.equal("activadoEn" in cambioDeFoto({ ...pendiente, activadoEn: 7 }, "https://foto/b"), false);
});

test("aviso de aprobada según el rol al decidir (RF-25, plan pregunta 2)", () => {
  assert.deepEqual(aviso("identidad_aprobada", { rol: "cliente", activado: false }), {
    title: "Identidad validada",
    body: "Ya puedes pedir viajes en Ride.",
  });
  assert.deepEqual(aviso("identidad_aprobada", { rol: "conductor", activado: false, previa: true }), {
    title: "Identidad validada",
    body: "Ya puedes pedir viajes. Para conducir, envía tu registro de conductor.",
  });
  assert.equal(aviso("identidad_aprobada", { rol: "conductor", activado: true, previa: true }).body, "Un administrador aprobó tus fotos. Ya puedes aceptar solicitudes.");
  assert.equal(aviso("identidad_aprobada", { rol: "conductor", activado: true }).body, "Ya puedes recibir solicitudes en Ride.");
});

test("avisos del registro de conductor sin fotos (RF-25, RF-33)", () => {
  assert.deepEqual(aviso("identidad_registro_aprobado", { previa: true }), { title: "Registro de conductor aprobado", body: "Ya puedes aceptar solicitudes." });
  assert.deepEqual(aviso("identidad_registro_aprobado", {}), { title: "Registro de conductor aprobado", body: "Ya puedes recibir solicitudes en Ride." });
  assert.deepEqual(aviso("identidad_registro_rechazado", {}), { title: "Revisa tu registro de conductor", body: "Abre Ride para ver qué corregir." });
  // Aprobado, pero la exigencia pide una tarjeta que no está aprobada ("Falta la tarjeta").
  const falta = { title: "Registro de conductor aprobado", body: "Falta que un administrador revise tu tarjeta de propiedad." };
  assert.deepEqual(aviso("identidad_registro_aprobado", { faltaTarjeta: true }), falta);
  assert.deepEqual(aviso("identidad_registro_aprobado", { faltaTarjeta: true, previa: true }), falta);
  assert.deepEqual(aviso("identidad_aprobada", { rol: "conductor", activado: true, faltaTarjeta: true }), falta);
  assert.deepEqual(aviso("identidad_aprobada", { rol: "conductor", activado: true, previa: true, faltaTarjeta: true }), falta);
  for (const tipo of ["identidad_registro_aprobado", "identidad_registro_rechazado"]) {
    const a = aviso(tipo, { previa: false });
    assert.ok(!/membres|comisi|saldo|pago|https?:/i.test(`${a.title} ${a.body}`), tipo);
  }
});

test("los envíos de clientes, conductores y tarjetas avisan a los administradores (004 RF-18, CA-8)", () => {
  assert.deepEqual(aviso("identidad_por_revisar", { nombre: "Ana", rol: "cliente" }), {
    title: "Nuevo cliente por validar",
    body: "Ana envió sus fotos para validar su identidad.",
  });
  assert.equal(aviso("identidad_por_revisar", { nombre: "Ana", rol: "conductor" }).title, "Nuevo conductor por validar");
  assert.match(aviso("tarjeta_por_revisar", {}).body, /^Un conductor envió la tarjeta/);
});

test("en modo cliente, el registro enviado por la app con su tarjeta se decide con las fotos; uno viejo no (RF-16, respuesta 32)", () => {
  const perfil = { rol: "cliente", ...REGISTRO };
  const app = { registro: { pendiente: false, origen: "app", tarjeta: "moto" } };
  const r = aprobarCon(perfil, app);
  assert.deepEqual([r.rol, r.activado, r.cambios.activadoEn], ["cliente", true, AHORA]);
  assert.equal(aprobarCon(perfil, { registro: { origen: "perfil" } }).activado, false);
  assert.equal(aprobarCon({ ...perfil, solicitudConductor: false }, app).activado, false);
  const no = decidir(enRevision(app), { envioId: "e1", decision: "rechazar", tipo: "datos", motivo: "Placa", por: "a", perfil }, AHORA);
  assert.equal(no.rechazaRegistro, true);
  assert.deepEqual(no.perfil, { solicitudConductor: false });
  const texto = (faltaTarjeta) => aviso("identidad_aprobada", { rol: "cliente", activado: true, registroAprobado: true, faltaTarjeta }).body;
  assert.equal(texto(false), "Ya puedes pedir viajes y también conducir en Ride.");
  assert.match(texto(true), /falta que un administrador revise tu tarjeta/);
});

test("aprobar por separado valida la cara y deja el registro pendiente (respuesta 34)", () => {
  const app = { registro: { pendiente: false, origen: "app", tarjeta: "moto", enviadoEn: 3 } };
  const con = (perfil, extra = app) => decidir(enRevision(extra), { envioId: "e1", decision: "aprobar", separado: true, foto: FOTO, por: "a", perfil: { foto: ENVIO.fotoPerfil, ...perfil } }, AHORA);
  for (const rol of ["conductor", "cliente"]) {
    const r = con({ rol, ...REGISTRO });
    assert.deepEqual([r.cambios.identidad, r.activado, r.registroPendiente], ["validada", false, true]);
    assert.equal("activadoEn" in r.cambios, false);
    assert.deepEqual(r.cambios.registro, { pendiente: true, enviadoEn: 3 });
  }
  // Escrito en el perfil, sin anotar: entra con la fecha de ahora.
  assert.deepEqual(con({ rol: "conductor", ...REGISTRO }, {}).cambios.registro, { pendiente: true, enviadoEn: AHORA });
  assert.equal(con({ rol: "cliente" }).registroPendiente, false);
  const activo = con({ rol: "conductor", ...REGISTRO }, { ...app, activadoEn: 7 });
  assert.deepEqual([activo.registroPendiente, activo.activado, activo.cambios.registro.pendiente], [false, true, false]);
  assert.match(aviso("identidad_aprobada", { rol: "cliente", registroPendiente: true }).body, /sigue en revisión/);
  assert.equal(aviso("identidad_registro_rechazado", { motivo: " Otro modelo " }).body, "Otro modelo");
});

test("cuenta eliminada: sin activación ni tarjetas en la lista del administrador", () => {
  const c = cuentaEliminada({ identidad: "validada", activadoEn: 1, tarjetaEnUso: true, tarjetaSueltaDesde: 5, tarjetas: { moto: {} } }, { borrar: "<borrar>" });
  assert.deepEqual([c.activadoEn, c.tarjetas, c.tarjetaEnUso, c.tarjetaSueltaDesde], [null, null, false, "<borrar>"]);
  assert.equal("tarjetaSueltaDesde" in cuentaEliminada({ identidad: "validada" }), false);
});
