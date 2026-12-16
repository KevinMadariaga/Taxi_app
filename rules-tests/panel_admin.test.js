// Reglas que usa el panel del administrador: pagos de membresía, pausa de un
// conductor y lectura de los viajes.

import { test, describe, before, after, beforeEach } from 'node:test';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import {
  crearEntorno, sembrarActores, sembrar, como, solicitud,
  assertFails, assertSucceeds,
  CLIENTE, CONDUCTOR, OTRO_CONDUCTOR, ADMIN,
} from './helpers.js';

let env;
before(async () => { env = await crearEntorno(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await sembrarActores(env);
});

const ahora = () => firebase.firestore.FieldValue.serverTimestamp();

describe('pagos_membresia', () => {
  const pago = (cambios = {}) => ({
    conductorId: CONDUCTOR,
    conductorNombre: 'Jairo',
    dias: 30,
    valor: 30000,
    creadoPor: ADMIN,
    creadoEn: ahora(),
    ...cambios,
  });

  test('el admin los crea y los lee; un conductor ni lo uno ni lo otro', async () => {
    const admin = como(env, ADMIN).collection('pagos_membresia');
    await assertSucceeds(admin.add(pago()));
    await assertSucceeds(admin.where('conductorId', '==', CONDUCTOR).get());
    const conductor = como(env, CONDUCTOR).collection('pagos_membresia');
    await assertFails(conductor.add(pago({ creadoPor: CONDUCTOR })));
    await assertFails(conductor.where('conductorId', '==', CONDUCTOR).get());
  });

  test('con datos válidos y firmado por quien aprueba', async () => {
    const db = como(env, ADMIN).collection('pagos_membresia');
    for (const malo of [
      { creadoPor: 'otro-admin' }, { dias: 0 }, { valor: -1 },
      { valor: '30000' }, { creadoEn: new Date(2020, 1, 1) },
    ]) {
      await assertFails(db.add(pago(malo)));
    }
  });

  test('ni el admin los edita o los borra', async () => {
    await sembrar(env, 'pagos_membresia/p1', { conductorId: CONDUCTOR, valor: 1 });
    const ref = como(env, ADMIN).doc('pagos_membresia/p1');
    await assertFails(ref.update({ valor: 2 }));
    await assertFails(ref.delete());
  });

  test('aprobar guarda la membresía y el pago juntos', async () => {
    const db = como(env, ADMIN);
    const lote = db.batch();
    lote.set(db.doc(`usuarios/${OTRO_CONDUCTOR}`), { membresia: 'activa' }, { merge: true });
    lote.set(db.collection('pagos_membresia').doc(), pago({ conductorId: OTRO_CONDUCTOR }));
    await assertSucceeds(lote.commit());
  });
});

describe('sanciones_conductores: pausa puesta por el admin', () => {
  const pausa = () => ({
    bloqueadoHasta: new Date(Date.now() + 3600000),
    pausadoPor: ADMIN,
    actualizadoEn: ahora(),
  });
  const ref = (uid) => como(env, uid).doc(`sanciones_conductores/${CONDUCTOR}`);

  test('el admin pausa, con o sin documento previo, sin tocar el conteo', async () => {
    await assertSucceeds(ref(ADMIN).set(pausa(), { merge: true }));
    await assertSucceeds(ref(ADMIN).set(pausa(), { merge: true }));
    await assertFails(ref(ADMIN).set({ ...pausa(), cancelaciones: [] }, { merge: true }));
    await assertFails(ref(ADMIN).set({ ...pausa(), pausadoPor: 'otro' }, { merge: true }));
    await assertFails(ref(ADMIN).delete());
  });

  test('el conductor no se la quita', async () => {
    await assertSucceeds(ref(ADMIN).set(pausa()));
    await assertFails(ref(CONDUCTOR).update({ bloqueadoHasta: new Date(0) }));
    await assertFails(ref(CONDUCTOR).set({ ...pausa(), pausadoPor: CONDUCTOR }));
    await assertFails(ref(CONDUCTOR).delete());
  });
});

describe('solicitudes: el admin las ve pero no las toca', () => {
  beforeEach(() => sembrar(
    env, 'solicitudes/s1', solicitud({ estado: 'en ruta', conductorId: CONDUCTOR }),
  ));

  test('lee los viajes en curso y los de un conductor', async () => {
    const viajes = como(env, ADMIN).collection('solicitudes');
    await assertSucceeds(viajes.where('estado', 'in', ['buscando', 'en ruta']).get());
    await assertSucceeds(viajes.where('conductor.id', '==', CONDUCTOR).get());
    await assertFails(
      como(env, CLIENTE).collection('solicitudes').where('estado', 'in', ['en ruta']).get(),
    );
  });

  test('no las cambia ni las borra', async () => {
    const ref = como(env, ADMIN).doc('solicitudes/s1');
    await assertFails(ref.update({ estado: 'cancelado' }));
    await assertFails(ref.delete());
  });
});
