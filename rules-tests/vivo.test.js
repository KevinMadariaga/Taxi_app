// `solicitudes/{id}/vivo/posicion`: la posición del conductor en el viaje.
import { test, before, after, beforeEach } from 'node:test';
import { serverTimestamp } from 'firebase/firestore';
import {
  crearEntorno, sembrarActores, sembrar, como, solicitud,
  assertFails, assertSucceeds,
  CLIENTE, OTRO_CLIENTE, CONDUCTOR, OTRO_CONDUCTOR, ADMIN,
} from './helpers.js';

let env;
before(async () => { env = await crearEntorno(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await sembrarActores(env);
  await sembrar(env, 'solicitudes/ruta', solicitud({ estado: 'en ruta', conductorId: CONDUCTOR }));
  await sembrar(env, 'solicitudes/terminada', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
});

const punto = (extra = {}) => ({ lat: 8.2, lng: -73.3, updatedAt: serverTimestamp(), ...extra });
const ref = (uid, viaje = 'ruta', doc = 'posicion') =>
  como(env, uid).doc(`solicitudes/${viaje}/vivo/${doc}`);

test('el conductor asignado escribe y lo leen los del viaje y el admin', async () => {
  await assertSucceeds(ref(CONDUCTOR).set(punto()));
  await assertSucceeds(ref(CONDUCTOR).set(punto({ lat: 8.3 })));
  for (const uid of [CLIENTE, CONDUCTOR, ADMIN]) await assertSucceeds(ref(uid).get());
  for (const uid of [OTRO_CLIENTE, OTRO_CONDUCTOR]) await assertFails(ref(uid).get());
});

test('escribe en todo el viaje, desde que acepta', async () => {
  for (const estado of ['asignado', 'en espera', 'en camino', 'en ruta']) {
    await sembrar(env, 'solicitudes/ruta', solicitud({ estado, conductorId: CONDUCTOR }));
    await assertSucceeds(ref(CONDUCTOR).set(punto()));
  }
});

test('nadie más escribe, ni terminado el viaje, ni con otros datos, ni borra', async () => {
  for (const uid of [CLIENTE, OTRO_CONDUCTOR, ADMIN]) await assertFails(ref(uid).set(punto()));
  await assertFails(ref(CONDUCTOR, 'terminada').set(punto()));
  await assertFails(ref(CONDUCTOR, 'ruta', 'otro').set(punto()));
  await assertFails(ref(CONDUCTOR).set(punto({ estado: 'completado' })));
  await assertFails(ref(CONDUCTOR).set(punto({ lat: 'x' })));
  await assertSucceeds(ref(CONDUCTOR).set(punto()));
  await assertFails(ref(CONDUCTOR).delete());
});
