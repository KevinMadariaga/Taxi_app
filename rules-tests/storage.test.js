// Reglas de `storage.rules` — auditoría de seguridad: antes NO EXISTÍA este
// archivo (ni un bloque `storage` en firebase.json), así que lo que regía en
// producción era lo que hubiera quedado en la consola de Firebase, sin
// versionar ni testear. Estas pruebas ejercitan la regla endurecida contra
// el emulador de Storage, igual que `solicitudes.test.js` hace con Firestore.
//
// Requiere el emulador de Storage (`firebase emulators:exec --only storage`,
// ver el script "test" de package.json).

import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { test, describe, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

const aqui = dirname(fileURLToPath(import.meta.url));
const REGLAS = join(aqui, '..', 'storage.rules');

const DUENO = 'usuario-1';
const OTRO = 'usuario-2';

// 4 bytes válidos de PNG (firma mínima) — el contenido no importa para las
// reglas, solo `contentType`/`size`, pero un buffer no vacío es más realista
// que subir 0 bytes.
const IMG = Buffer.from([0x89, 0x50, 0x4e, 0x47]);

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-taxi-rules',
    // La regla de los comprobantes lee el rol en Firestore.
    firestore: {
      rules: readFileSync(join(aqui, '..', 'firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
    storage: {
      rules: readFileSync(REGLAS, 'utf8'),
      host: '127.0.0.1',
      port: 9199,
    },
  });
});
after(async () => { await env.cleanup(); });

const como = (uid) => env.authenticatedContext(uid).storage();
const comoAnonimo = () => env.unauthenticatedContext().storage();

describe('usuarios/{uid}/... — foto de perfil y de vehículo', () => {
  test('el dueño sube su propia foto (image/webp)', async () => {
    await assertSucceeds(
      como(DUENO).ref(`usuarios/${DUENO}/profile_1.webp`)
        .put(IMG, { contentType: 'image/webp' }),
    );
  });

  test('nadie puede escribir en la carpeta de otro usuario', async () => {
    await assertFails(
      como(OTRO).ref(`usuarios/${DUENO}/profile_1.webp`)
        .put(IMG, { contentType: 'image/webp' }),
    );
  });

  test('un anónimo no puede subir nada', async () => {
    await assertFails(
      comoAnonimo().ref(`usuarios/${DUENO}/profile_1.webp`)
        .put(IMG, { contentType: 'image/webp' }),
    );
  });

  // Antes de esta regla, cualquier archivo (PDF, APK, lo que sea) podía
  // subirse a la carpeta de fotos.
  test('no se puede subir un archivo que no sea imagen', async () => {
    await assertFails(
      como(DUENO).ref(`usuarios/${DUENO}/profile_1.webp`)
        .put(IMG, { contentType: 'application/pdf' }),
    );
  });

  test('no se puede subir un archivo mayor a 5 MB', async () => {
    const grande = Buffer.alloc(5 * 1024 * 1024 + 1, 1);
    await assertFails(
      como(DUENO).ref(`usuarios/${DUENO}/profile_1.webp`)
        .put(grande, { contentType: 'image/webp' }),
    );
  });

  test('cualquier autenticado LEE la foto de cualquiera (se muestra entre roles)', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.storage().ref(`usuarios/${DUENO}/profile_1.webp`).put(IMG);
    });
    await assertSucceeds(
      como(OTRO).ref(`usuarios/${DUENO}/profile_1.webp`).getDownloadURL(),
    );
  });

  test('un anónimo no lee nada', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.storage().ref(`usuarios/${DUENO}/profile_1.webp`).put(IMG);
    });
    await assertFails(
      comoAnonimo().ref(`usuarios/${DUENO}/profile_1.webp`).getDownloadURL(),
    );
  });

  test('el dueño borra su propia foto; otro usuario no puede', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.storage().ref(`usuarios/${DUENO}/profile_1.webp`).put(IMG);
    });
    await assertFails(como(OTRO).ref(`usuarios/${DUENO}/profile_1.webp`).delete());
    await assertSucceeds(como(DUENO).ref(`usuarios/${DUENO}/profile_1.webp`).delete());
  });
});

describe('comprobantes/{uid}/... — pago de la membresía', () => {
  // Un archivo por prueba: ya subido no se puede reemplazar.
  let ruta;
  let n = 0;
  const ADMIN = 'admin-comprobantes';
  const subir = (uid, opciones = { contentType: 'image/webp' }) =>
    como(uid).ref(ruta).put(IMG, opciones);
  before(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc(`usuarios/${ADMIN}`).set({ rol: 'Admin' });
      // `role` lo puede escribir cualquiera: no cuenta.
      await db.doc(`usuarios/${OTRO}`).set({ rol: 'cliente', role: 'admin' });
    });
  });
  beforeEach(() => { ruta = `comprobantes/${DUENO}/pago_${++n}.webp`; });

  test('el dueño sube el suyo; otro no, ni algo que no sea imagen', async () => {
    await assertFails(subir(OTRO));
    await assertFails(subir(DUENO, { contentType: 'application/pdf' }));
    await assertSucceeds(subir(DUENO));
  });

  test('lo ven el dueño y un admin; nadie más', async () => {
    await assertSucceeds(subir(DUENO));
    await assertSucceeds(como(DUENO).ref(ruta).getDownloadURL());
    await assertSucceeds(como(ADMIN).ref(ruta).getDownloadURL());
    await assertFails(como(OTRO).ref(ruta).getDownloadURL());
    await assertFails(comoAnonimo().ref(ruta).getDownloadURL());
  });

  test('no se reemplaza ni se borra', async () => {
    await assertSucceeds(subir(DUENO));
    await assertFails(subir(DUENO));
    await assertFails(como(DUENO).ref(ruta).delete());
  });
});

describe('validaciones/{uid}/{envioId}/... — capturas de identidad (002 RF-34, CA-15)', () => {
  // Un envío por prueba: ya subida, una captura no se reemplaza.
  let carpeta;
  let n = 0;
  const ADMIN = 'admin-validaciones';
  const CONDUCTOR_AJENO = 'conductor-ajeno';
  before(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc(`usuarios/${ADMIN}`).set({ rol: 'admin' });
      await db.doc(`usuarios/${CONDUCTOR_AJENO}`).set({ rol: 'conductor', role: 'admin' });
    });
  });
  beforeEach(() => { carpeta = `validaciones/${DUENO}/envio_${++n}`; });
  const subir = (uid, archivo = '1.jpg', opciones = { contentType: 'image/jpeg' }) =>
    como(uid).ref(`${carpeta}/${archivo}`).put(IMG, opciones);

  test('el dueño sube 1, 2 y 3 una vez; no las reemplaza, lee ni borra', async () => {
    for (const archivo of ['1.jpg', '2.jpg', '3.jpg']) await assertSucceeds(subir(DUENO, archivo));
    await assertFails(subir(DUENO));
    await assertFails(como(DUENO).ref(`${carpeta}/1.jpg`).getDownloadURL());
    await assertFails(como(DUENO).ref(`${carpeta}/1.jpg`).delete());
  });

  test('solo imágenes de menos de 5 MB, solo 1, 2 y 3, y solo en su carpeta', async () => {
    await assertFails(subir(DUENO, '1.jpg', { contentType: 'application/pdf' }));
    await assertFails(
      como(DUENO).ref(`${carpeta}/1.jpg`)
        .put(Buffer.alloc(5 * 1024 * 1024 + 1, 1), { contentType: 'image/jpeg' }),
    );
    // `referencia.jpg` la copia el servidor.
    await assertFails(subir(DUENO, 'referencia.jpg'));
    await assertFails(subir(DUENO, '4.jpg'));
    await assertFails(subir(OTRO));
    await assertFails(comoAnonimo().ref(`${carpeta}/1.jpg`).put(IMG, { contentType: 'image/jpeg' }));
  });

  test('las lee un administrador; cliente y otro conductor no', async () => {
    await assertSucceeds(subir(DUENO));
    await assertSucceeds(como(ADMIN).ref(`${carpeta}/1.jpg`).getDownloadURL());
    await assertFails(como(OTRO).ref(`${carpeta}/1.jpg`).getDownloadURL());
    await assertFails(como(CONDUCTOR_AJENO).ref(`${carpeta}/1.jpg`).getDownloadURL());
    await assertFails(comoAnonimo().ref(`${carpeta}/1.jpg`).getDownloadURL());
    await assertFails(como(ADMIN).ref(`${carpeta}/1.jpg`).delete());
  });

  test('la copia de referencia del servidor tampoco la lee el dueño', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.storage().ref(`${carpeta}/referencia.jpg`).put(IMG);
    });
    await assertFails(como(DUENO).ref(`${carpeta}/referencia.jpg`).getDownloadURL());
    await assertSucceeds(como(ADMIN).ref(`${carpeta}/referencia.jpg`).getDownloadURL());
  });
});

describe('tarjetas/{uid}/{envioId}/... — tarjeta de propiedad (004 D-25, CA-34)', () => {
  // Un envío por prueba: ya subida, una cara no se reemplaza.
  let carpeta;
  let n = 0;
  const ADMIN = 'admin-tarjetas';
  const CONDUCTOR_AJENO = 'conductor-ajeno-tarjetas';
  before(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc(`usuarios/${ADMIN}`).set({ rol: 'administrador' });
      // `role` lo puede escribir cualquiera: no cuenta.
      await db.doc(`usuarios/${CONDUCTOR_AJENO}`).set({ rol: 'conductor', role: 'admin' });
    });
  });
  beforeEach(() => { carpeta = `tarjetas/${DUENO}/envio_${++n}`; });
  const subir = (uid, archivo = 'frente.jpg', opciones = { contentType: 'image/jpeg' }) =>
    como(uid).ref(`${carpeta}/${archivo}`).put(IMG, opciones);

  test('el dueño sube frente y reverso una vez; no las reemplaza ni las borra', async () => {
    for (const archivo of ['frente.jpg', 'reverso.jpg']) await assertSucceeds(subir(DUENO, archivo));
    await assertFails(subir(DUENO));
    await assertFails(subir(DUENO, 'reverso.jpg'));
    await assertFails(como(DUENO).ref(`${carpeta}/frente.jpg`).delete());
  });

  test('solo frente y reverso, imágenes de menos de 5 MB y en su carpeta', async () => {
    await assertFails(subir(DUENO, 'frente.jpg', { contentType: 'application/pdf' }));
    await assertFails(
      como(DUENO).ref(`${carpeta}/frente.jpg`)
        .put(Buffer.alloc(5 * 1024 * 1024 + 1, 1), { contentType: 'image/jpeg' }),
    );
    await assertFails(subir(DUENO, 'otra.jpg'));
    await assertFails(subir(DUENO, '1.jpg'));
    await assertFails(subir(OTRO));
    await assertFails(comoAnonimo().ref(`${carpeta}/frente.jpg`).put(IMG, { contentType: 'image/jpeg' }));
  });

  test('el dueño no se pone el metadato `registrado` (lo pone el servidor)', async () => {
    for (const valor of ['true', 'false', '']) {
      await assertFails(subir(DUENO, 'frente.jpg', {
        contentType: 'image/jpeg', customMetadata: { registrado: valor },
      }));
    }
    // Otro metadato no estorba.
    await assertSucceeds(subir(DUENO, 'frente.jpg', {
      contentType: 'image/jpeg', customMetadata: { origen: 'app' },
    }));
  });

  test('ya registrada por el servidor, el dueño no le cambia ni le quita el metadato', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.storage().ref(`${carpeta}/frente.jpg`)
        .put(IMG, { contentType: 'image/jpeg', customMetadata: { registrado: 'true' } });
    });
    await assertFails(como(DUENO).ref(`${carpeta}/frente.jpg`)
      .updateMetadata({ customMetadata: { registrado: null } }));
    await assertFails(subir(DUENO));
  });

  test('las leen el dueño y un administrador; otro usuario no', async () => {
    await assertSucceeds(subir(DUENO));
    await assertSucceeds(como(DUENO).ref(`${carpeta}/frente.jpg`).getDownloadURL());
    await assertSucceeds(como(ADMIN).ref(`${carpeta}/frente.jpg`).getDownloadURL());
    await assertFails(como(OTRO).ref(`${carpeta}/frente.jpg`).getDownloadURL());
    await assertFails(como(CONDUCTOR_AJENO).ref(`${carpeta}/frente.jpg`).getDownloadURL());
    await assertFails(comoAnonimo().ref(`${carpeta}/frente.jpg`).getDownloadURL());
    await assertFails(como(ADMIN).ref(`${carpeta}/frente.jpg`).delete());
    await assertFails(como(ADMIN).ref(`${carpeta}/reverso.jpg`).put(IMG, { contentType: 'image/jpeg' }));
  });
});

describe('fotos_aprobadas/{uid}/... — foto aprobada del conductor (002 RF-28, CA-13)', () => {
  const ruta = `fotos_aprobadas/${DUENO}/envio_1.jpg`;
  before(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.storage().ref(ruta).put(IMG);
    });
  });

  test('nadie de la app la escribe ni la borra, ni el dueño', async () => {
    await assertFails(como(DUENO).ref(ruta).put(IMG, { contentType: 'image/jpeg' }));
    await assertFails(
      como(DUENO).ref(`fotos_aprobadas/${DUENO}/nueva.jpg`).put(IMG, { contentType: 'image/jpeg' }),
    );
    await assertFails(como(DUENO).ref(ruta).delete());
    await assertFails(como(OTRO).ref(ruta).delete());
  });

  test('la lee cualquiera con sesión; un anónimo no', async () => {
    await assertSucceeds(como(OTRO).ref(ruta).getDownloadURL());
    await assertSucceeds(como(DUENO).ref(ruta).getDownloadURL());
    await assertFails(comoAnonimo().ref(ruta).getDownloadURL());
  });
});

describe('cualquier otra ruta', () => {
  test('denegada por defecto', async () => {
    await assertFails(
      como(DUENO).ref('otra_carpeta/archivo.webp')
        .put(IMG, { contentType: 'image/webp' }),
    );
  });
});
