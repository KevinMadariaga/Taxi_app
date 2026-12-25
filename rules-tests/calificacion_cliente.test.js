// Calificación que el CONDUCTOR le da al cliente al terminar el viaje
// (`ResumenViajeFirebaseService.guardarCalificacionAlCliente`) y lectura del
// promedio agregado en `calificaciones_clientes/{uid}`.

import { test, describe, before, after, beforeEach } from 'node:test';
import firebase from 'firebase/compat/app';
import {
  crearEntorno, sembrarActores, sembrar, sembrarComision, como, solicitud,
  assertFails, assertSucceeds,
  CLIENTE, OTRO_CLIENTE, CONDUCTOR, OTRO_CONDUCTOR, ADMIN,
} from './helpers.js';

let env;
before(async () => { env = await crearEntorno(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await sembrarActores(env);
});

const calificar = (puntaje = 4) => ({
  calificacionCliente: puntaje,
  comentarioCalificacionCliente: 'Puntual',
  fechaCalificacionCliente: new Date(),
});

describe('solicitudes — el conductor califica al cliente', () => {
  test('el conductor asignado califica un viaje completado', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
    await assertSucceeds(como(env, CONDUCTOR).doc('solicitudes/s1').update(calificar()));
  });

  test('otro conductor no puede calificar un viaje que no fue suyo', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
    await assertFails(como(env, OTRO_CONDUCTOR).doc('solicitudes/s1').update(calificar()));
  });

  test('el cliente no puede ponerse su propia calificación', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
    await assertFails(como(env, CLIENTE).doc('solicitudes/s1').update(calificar(5)));
  });

  test('no se califica un viaje en curso ni uno cancelado', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'en ruta', conductorId: CONDUCTOR }));
    await assertFails(como(env, CONDUCTOR).doc('solicitudes/s1').update(calificar()));
    await sembrar(env, 'solicitudes/s2', solicitud({ estado: 'cancelado', conductorId: CONDUCTOR }));
    await assertFails(como(env, CONDUCTOR).doc('solicitudes/s2').update(calificar()));
  });

  test('una cuenta conductor no la cuela sobre una solicitud en buscando', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(como(env, OTRO_CONDUCTOR).doc('solicitudes/s1').update(calificar(1)));
  });

  test('una calificación ya puesta no se reescribe', async () => {
    await sembrar(env, 'solicitudes/s1', {
      ...solicitud({ estado: 'completado', conductorId: CONDUCTOR }),
      calificacionCliente: 5,
    });
    await assertFails(como(env, CONDUCTOR).doc('solicitudes/s1').update(calificar(1)));
  });

  test('puntaje fuera de 1–5 o no numérico se rechaza', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
    const db = como(env, CONDUCTOR).doc('solicitudes/s1');
    await assertFails(db.update(calificar(0)));
    await assertFails(db.update(calificar(6)));
    await assertFails(db.update(calificar('5')));
  });

  test('calificar no sirve para colar otros campos', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
    await assertFails(
      como(env, CONDUCTOR).doc('solicitudes/s1').update({ ...calificar(), 'tarifa.total': 0 }),
    );
  });

  test('la calificación del cliente al conductor sigue funcionando', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
    await assertSucceeds(
      como(env, CLIENTE).doc('solicitudes/s1').update({ calificacion: 5 }),
    );
  });
});

describe('solicitudes — el cliente califica al conductor', () => {
  const s1 = (uid) => como(env, uid).doc('solicitudes/s1');
  const calificarConductor = (puntaje = 1) => s1(CLIENTE).update({
    calificacion: puntaje, comentarioCalificacion: 'x', fechaCalificacion: new Date(),
  });

  test('solo un viaje completado', async () => {
    for (const estado of ['buscando', 'asignado', 'en espera', 'en camino', 'en ruta', 'cancelado', 'sin respuesta']) {
      await sembrar(env, 'solicitudes/s1',
        solicitud({ estado, conductorId: estado === 'buscando' ? undefined : CONDUCTOR }));
      await assertFails(calificarConductor());
      await assertFails(s1(CLIENTE).update({ calificacion_cliente: 1 }));
    }
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
    await assertFails(como(env, OTRO_CLIENTE).doc('solicitudes/s1').update({ calificacion: 1 }));
    await assertSucceeds(calificarConductor());
  });

  test('una sola vez; repetir la misma por un reintento sí', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
    for (const malo of [0, 6, '5', null]) await assertFails(calificarConductor(malo));
    await assertSucceeds(calificarConductor(4));
    await assertSucceeds(calificarConductor(4));
    await assertFails(calificarConductor(1));
    await assertFails(s1(CLIENTE).update({ calificacion: firebase.firestore.FieldValue.delete() }));
  });

  test('no se crea una solicitud ya calificada', async () => {
    const nueva = como(env, CLIENTE).doc('solicitudes/nueva');
    await assertFails(nueva.set({ ...solicitud(), calificacion: 1 }));
    await assertFails(nueva.set({ ...solicitud(), calificacionCliente: 5 }));
    await assertSucceeds(nueva.set(solicitud()));
  });

  for (const [fase, config] of [
    ['hoy', { entradaEnVigor: null }],
    ['tras terminar membresías', { entradaEnVigor: null, finMembresia: new Date(Date.now() - 3600e3) }],
    ['desde la entrada en vigor', {}],
  ]) {
    test(`${fase}: el dueño no pone conductor, ni termina el viaje, ni cancela como conductor`, async () => {
      await sembrarComision(env, config);
      await sembrar(env, 'solicitudes/s1', solicitud());
      const conductor = { id: CONDUCTOR };
      for (const estado of ['buscando', 'en ruta', 'completado', 'cancelado']) {
        await assertFails(s1(CLIENTE).update({ conductor, estado }));
      }
      await assertFails(s1(CLIENTE).update({ estado: 'completado' }));
      await assertFails(s1(CLIENTE).update({ cancelledBy: 'Conductor ' }));
      await assertSucceeds(s1(CLIENTE).update({ estado: 'cancelado', cancelledBy: 'cliente' }));

      await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'en ruta', conductorId: CONDUCTOR }));
      await assertFails(s1(CLIENTE).update({ estado: 'completado' }));
      await assertFails(s1(CLIENTE).update({ estado: 'cancelado', cancelledBy: 'conductor' }));
      await assertSucceeds(s1(CONDUCTOR).update({ estado: 'completado' }));
    });
  }
});

describe('promedio del conductor: solo lo escribe el servidor', () => {
  const CLAVES = ['calificacionConductor', 'calificacionPromedio', 'ratingPromedio', 'rating',
    'calificacion', 'totalCalificaciones', 'ratingCount', 'totalRatings'];

  test('en su perfil', async () => {
    const perfil = como(env, CONDUCTOR).doc(`usuarios/${CONDUCTOR}`);
    for (const clave of CLAVES) await assertFails(perfil.set({ [clave]: 5 }, { merge: true }));
    await assertSucceeds(perfil.set({ nombre: 'Ana' }, { merge: true }));
    // Con un promedio ya puesto, lo demás se sigue guardando; borrarlo no.
    await sembrar(env, `usuarios/${CONDUCTOR}`, { rol: 'conductor', calificacionPromedio: 3, totalCalificaciones: 9 });
    await assertSucceeds(perfil.set({ nombre: 'Ana' }, { merge: true }));
    await assertFails(perfil.update({ calificacionPromedio: firebase.firestore.FieldValue.delete() }));
    // Ni borrando el perfil y naciendo con otro.
    await assertSucceeds(perfil.delete());
    await assertFails(perfil.set({ rol: 'conductor', calificacionPromedio: 5 }));
    await assertSucceeds(perfil.set({ rol: 'conductor' }));
  });

  test('en el viaje en curso', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'en ruta', conductorId: CONDUCTOR }));
    for (const uid of [CONDUCTOR, CLIENTE]) {
      for (const clave of CLAVES) {
        await assertFails(como(env, uid).doc('solicitudes/s1').update({ [`conductor.${clave}`]: 5 }));
      }
    }
    await assertSucceeds(como(env, CONDUCTOR).doc('solicitudes/s1').update({ 'conductor.lat': 8.2, 'conductor.lng': -73.3 }));
  });
});

describe('calificaciones_clientes — promedio agregado', () => {
  beforeEach(async () => {
    await sembrar(env, `calificaciones_clientes/${CLIENTE}`, { promedio: 4.5, total: 2 });
  });

  test('el cliente lee su propio promedio', async () => {
    await assertSucceeds(como(env, CLIENTE).doc(`calificaciones_clientes/${CLIENTE}`).get());
  });

  test('un conductor lee el promedio de un cliente', async () => {
    await assertSucceeds(como(env, OTRO_CONDUCTOR).doc(`calificaciones_clientes/${CLIENTE}`).get());
  });

  test('un admin lo lee', async () => {
    await assertSucceeds(como(env, ADMIN).doc(`calificaciones_clientes/${CLIENTE}`).get());
  });

  test('otro cliente no lo lee', async () => {
    await assertFails(como(env, OTRO_CLIENTE).doc(`calificaciones_clientes/${CLIENTE}`).get());
  });

  test('nadie lo escribe desde la app, ni el propio cliente', async () => {
    await assertFails(
      como(env, CLIENTE).doc(`calificaciones_clientes/${CLIENTE}`).set({ promedio: 5, total: 99 }),
    );
    await assertFails(
      como(env, CONDUCTOR).doc(`calificaciones_clientes/${CLIENTE}`).set({ promedio: 1, total: 1 }),
    );
  });
});
