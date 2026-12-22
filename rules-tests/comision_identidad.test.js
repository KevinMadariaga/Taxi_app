// Reglas de la comisión por carrera (spec 001) y la validación de identidad
// (spec 002), desde la entrada en vigor (`config/comision.entradaEnVigor`).
// Antes de ella todo sigue como hoy: lo prueban los demás archivos, que no
// siembran `config/comision`.
//
// Desde la entrada en vigor la app no asigna conductor, ni envía o acepta
// contraofertas: lo hacen funciones del servidor (Admin SDK, sin reglas).

import { test, describe, before, after, beforeEach } from 'node:test';
import { createRequire } from 'node:module';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import {
  crearEntorno, sembrarActores, sembrar, sembrarComision, sembrarEstado,
  como, comoAnonimo, solicitud, assertFails, assertSucceeds,
  CLIENTE, OTRO_CLIENTE, CONDUCTOR, OTRO_CONDUCTOR, ADMIN,
} from './helpers.js';

// La misma tabla que usan las funciones: reglas y servidor no pueden divergir.
const { CASOS } = createRequire(import.meta.url)('../functions/condicion_conductor.js');

const HORA = 60 * 60 * 1000;
const VALIDADO = { identidad: 'validada', saldo: 0 };
const { FieldValue } = firebase.firestore;

let env;
before(async () => { env = await crearEntorno(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await sembrarActores(env);
});

const leerAbierta = (uid) => como(env, uid).doc('solicitudes/s1').get();
const publicarPresencia = (uid) =>
  como(env, uid).doc(`conductores_conectados/${uid}`).set({ ubicacion: { lat: 8.24, lng: -73.35 } });

describe('nivel "puede recibir": solicitudes abiertas y presencia (RF-16, RF-66; 002 RF-2)', () => {
  beforeEach(async () => {
    await sembrarComision(env);
    await sembrar(env, 'solicitudes/s1', solicitud());
  });

  test('validado con saldo $0 lee las abiertas, las consulta y publica su presencia', async () => {
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    await assertSucceeds(leerAbierta(CONDUCTOR));
    await assertSucceeds(
      como(env, CONDUCTOR).collection('solicitudes').where('estado', '==', 'buscando').get(),
    );
    await assertSucceeds(publicarPresencia(CONDUCTOR));
  });

  test('sin documento de estado (con membresía activa de antes) no lee ni aparece', async () => {
    await assertFails(leerAbierta(CONDUCTOR));
    await assertFails(
      como(env, CONDUCTOR).collection('solicitudes').where('estado', '==', 'buscando').get(),
    );
    await assertFails(publicarPresencia(CONDUCTOR));
  });

  for (const [nombre, estado] of [
    ['en revisión', { identidad: 'en_revision', saldo: 50000 }],
    ['en pausa', { ...VALIDADO, pausadoHasta: new Date(Date.now() + HORA) }],
    ['deshabilitado', { ...VALIDADO, deshabilitado: true }],
  ]) {
    test(`${nombre}: no lee ni aparece`, async () => {
      await sembrarEstado(env, CONDUCTOR, estado);
      await assertFails(leerAbierta(CONDUCTOR));
      await assertFails(publicarPresencia(CONDUCTOR));
    });
  }

  test('un cliente que se pone rol de conductor no lee las abiertas', async () => {
    await sembrar(env, `usuarios/${OTRO_CLIENTE}`, { rol: 'conductor', tipoUsuario: 'conductor' });
    await assertFails(leerAbierta(OTRO_CLIENTE));
    await assertFails(publicarPresencia(OTRO_CLIENTE));
  });

  test('borrar y recrear el perfil no lo habilita', async () => {
    const NUEVO = 'conductor-recreado';
    const db = como(env, NUEVO);
    await assertSucceeds(db.doc(`usuarios/${NUEVO}`).set({ rol: 'conductor' }));
    await assertSucceeds(db.doc(`usuarios/${NUEVO}`).delete());
    await assertSucceeds(db.doc(`usuarios/${NUEVO}`).set({ rol: 'conductor', servicioActivo: false }));
    await assertFails(leerAbierta(NUEVO));
    await assertFails(publicarPresencia(NUEVO));
  });

  test('quien no puede recibir igual borra su presencia', async () => {
    await sembrar(env, `conductores_conectados/${CONDUCTOR}`, { ubicacion: { lat: 8.2, lng: -73.3 } });
    await assertSucceeds(como(env, CONDUCTOR).doc(`conductores_conectados/${CONDUCTOR}`).delete());
  });

  test('el viaje propio en curso lo sigue leyendo aunque pierda el nivel (002 RF-4)', async () => {
    await sembrar(env, 'solicitudes/s2', solicitud({ estado: 'en ruta', conductorId: CONDUCTOR }));
    await assertSucceeds(como(env, CONDUCTOR).doc('solicitudes/s2').get());
  });

  // Tabla compartida con `functions/condicion_conductor.js` (D-3).
  for (const caso of CASOS) {
    test(`CASOS: ${caso.nombre} → ${caso.recibir ? 'recibe' : 'no recibe'}`, async () => {
      const estado = caso.estado(Date.now());
      if (estado) await sembrarEstado(env, CONDUCTOR, estado);
      const esperar = caso.recibir ? assertSucceeds : assertFails;
      await esperar(leerAbierta(CONDUCTOR));
      await esperar(publicarPresencia(CONDUCTOR));
    });
  }
});

describe('antes de la entrada en vigor, todo como hoy', () => {
  test('con config/comision sin fecha, o con fecha futura, rige la membresía', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    for (const entradaEnVigor of [null, new Date(Date.now() + HORA)]) {
      await sembrarComision(env, { entradaEnVigor });
      await assertSucceeds(leerAbierta(CONDUCTOR));
      await assertSucceeds(publicarPresencia(CONDUCTOR));
    }
    await assertSucceeds(
      como(env, CONDUCTOR).doc('solicitudes/s1').update({ estado: 'asignado', conductor: { id: CONDUCTOR } }),
    );
  });
});

describe('asignación y contraofertas solo desde el servidor (RF-17, RF-37, RF-63; 002 RF-3)', () => {
  // CONDUCTOR: validado, con saldo de sobra y membresía activa de antes.
  beforeEach(async () => {
    await sembrarComision(env);
    await sembrarEstado(env, CONDUCTOR, { ...VALIDADO, saldo: 50000, primeraCarreraUsada: 'x' });
    await sembrar(env, 'solicitudes/s1', solicitud());
  });

  test('el conductor no se asigna a sí mismo, ni con el payload real de la app', async () => {
    await assertFails(
      como(env, CONDUCTOR).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: CONDUCTOR, nombre: 'Conductor' },
        estadoContraoferta: 'sin_contraoferta',
        contraoferta: { estado: 'sin_contraoferta', updatedAt: new Date() },
        'fecha de aceptacion conductor': FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      }),
    );
  });

  test('el conductor no envía contraoferta', async () => {
    const oferta = { estado: 'pendiente_cliente', valor: 15000, conductor: { id: CONDUCTOR } };
    await assertFails(
      como(env, CONDUCTOR).doc('solicitudes/s1').set({
        estado: 'buscando', estadoContraoferta: 'pendiente_cliente',
        contraoferta: oferta, contraofertas: { [CONDUCTOR]: oferta },
      }, { merge: true }),
    );
  });

  test('el dueño no acepta una contraoferta vigente desde la app', async () => {
    const oferta = { estado: 'pendiente_cliente', valor: 15000, conductor: { id: CONDUCTOR } };
    await sembrar(env, 'solicitudes/s1', { ...solicitud(), contraofertas: { [CONDUCTOR]: oferta } });
    await assertFails(
      como(env, CLIENTE).doc('solicitudes/s1').set({
        estado: 'asignado', conductor: { id: CONDUCTOR },
        fechaAceptacionContraoferta: FieldValue.serverTimestamp(),
        tarifa: { total: 15000 }, contraofertas: FieldValue.delete(),
      }, { merge: true }),
    );
  });

  test('el dueño no agrega ni modifica contraofertas, pero sí las borra', async () => {
    const oferta = { estado: 'pendiente_cliente', valor: 15000, conductor: { id: CONDUCTOR } };
    await sembrar(env, 'solicitudes/s1', {
      ...solicitud(), contraofertas: { [CONDUCTOR]: oferta, [OTRO_CONDUCTOR]: oferta },
    });
    const db = como(env, CLIENTE);
    await assertFails(db.doc('solicitudes/s1').update({ [`contraofertas.${OTRO_CLIENTE}`]: oferta }));
    await assertFails(db.doc('solicitudes/s1').update({ [`contraofertas.${CONDUCTOR}.valor`]: 1000 }));
    // TripRequestFirestoreService.rejectOffer
    await assertSucceeds(db.doc('solicitudes/s1').update({
      [`contraofertas.${OTRO_CONDUCTOR}`]: FieldValue.delete(),
      'contraoferta.estado': 'rechazada_cliente',
    }));
    // TripRequestFirestoreService.changeFare
    await assertSucceeds(db.doc('solicitudes/s1').set({
      valorServicioPropuesto: 9000, estado: 'buscando',
      estadoContraoferta: 'sin_contraoferta', updatedAt: FieldValue.serverTimestamp(),
      tarifa: { total: 9000, propuestaCliente: 9000 },
      contraoferta: { estado: 'sin_contraoferta', valor: null },
      contraofertas: FieldValue.delete(),
    }, { merge: true }));
  });

  test('un conductor que puede recibir solo suma una vista', async () => {
    const db = como(env, CONDUCTOR);
    await assertSucceeds(db.doc('solicitudes/s1').update({ vistasConductores: 1 }));
    await assertFails(db.doc('solicitudes/s1').update({ estado: 'cancelado' }));
  });

  test('sin validar no suma vistas', async () => {
    await assertFails(como(env, OTRO_CONDUCTOR).doc('solicitudes/s1').update({ vistasConductores: 1 }));
  });

  test('nadie cambia el conductor de un viaje asignado', async () => {
    await sembrar(env, 'solicitudes/s2', solicitud({ estado: 'asignado', conductorId: CONDUCTOR }));
    await assertFails(
      como(env, CLIENTE).doc('solicitudes/s2').update({ 'conductor.id': OTRO_CONDUCTOR }),
    );
    await assertFails(
      como(env, CONDUCTOR).doc('solicitudes/s2').update({ 'conductor.id': OTRO_CONDUCTOR }),
    );
  });

  test('nadie escribe ni cambia las fechas de aceptación (CA-40)', async () => {
    await sembrar(env, 'solicitudes/s2', {
      ...solicitud({ estado: 'asignado', conductorId: CONDUCTOR }),
      'fecha de aceptacion conductor': new Date(),
    });
    for (const uid of [CLIENTE, CONDUCTOR]) {
      const db = como(env, uid);
      await assertFails(db.doc('solicitudes/s2').update({ 'fecha de aceptacion conductor': new Date('2020-01-01') }));
      await assertFails(db.doc('solicitudes/s2').update({ fechaAceptacionContraoferta: new Date('2020-01-01') }));
    }
  });

  test('el asignado sigue escribiendo sus datos y el cliente el medio de pago', async () => {
    await sembrar(env, 'solicitudes/s2', solicitud({ estado: 'en ruta', conductorId: CONDUCTOR }));
    await assertSucceeds(
      como(env, CONDUCTOR).doc('solicitudes/s2').update({
        'conductor.ubicacion': { lat: 8.2, lng: -73.3 }, updatedAt: FieldValue.serverTimestamp(),
      }),
    );
    await assertSucceeds(
      como(env, CLIENTE).doc('solicitudes/s2').set(
        { paymentMethod: 'nequi', metodoPago: 'nequi', updatedAt: FieldValue.serverTimestamp() },
        { merge: true },
      ),
    );
  });
});

describe('foto del conductor en la solicitud (002 RF-28, RF-45, CA-13)', () => {
  const CLAVES = ['foto', 'fotoUrl', 'photoUrl', 'photo', 'imagen'];
  const APROBADA = 'https://fotos_aprobadas/conductor-1/e1.jpg';
  beforeEach(async () => {
    await sembrarComision(env);
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    await sembrar(env, 'solicitudes/s2', {
      ...solicitud({ estado: 'en ruta' }),
      conductor: { id: CONDUCTOR, foto: APROBADA },
    });
  });

  for (const clave of CLAVES) {
    test(`el asignado no cambia conductor.${clave}`, async () => {
      await assertFails(como(env, CONDUCTOR).doc('solicitudes/s2').update({
        [`conductor.${clave}`]: 'https://otra.jpg', updatedAt: FieldValue.serverTimestamp(),
      }));
    });
  }

  test('ni la borra, ni la cambia reescribiendo todo `conductor` (updateDriverInfo)', async () => {
    const db = como(env, CONDUCTOR);
    await assertFails(db.doc('solicitudes/s2').update({ 'conductor.foto': FieldValue.delete() }));
    await assertFails(db.doc('solicitudes/s2').set(
      { conductor: { id: CONDUCTOR, foto: 'https://otra.jpg' } }, { merge: true },
    ));
    // Lo que manda la app al editar el perfil en viaje, con la foto nueva.
    await assertFails(db.doc('solicitudes/s2').update({
      'conductor.nombre': 'Nuevo', 'conductor.foto': 'https://otra.jpg',
      updatedAt: FieldValue.serverTimestamp(),
    }));
  });

  test('sí actualiza su posición y sus demás datos', async () => {
    const db = como(env, CONDUCTOR);
    // TripFirestoreService.updateDriverPosition
    await assertSucceeds(db.doc('solicitudes/s2').update({
      'conductor.lat': 8.2, 'conductor.lng': -73.3,
      'conductor.lastUpdated': FieldValue.serverTimestamp(),
      'conductor.ubicacion.lat': 8.2, 'conductor.ubicacion.lng': -73.3,
      'conductor.ubicacion.lastUpdated': FieldValue.serverTimestamp(),
    }));
    await assertSucceeds(db.doc('solicitudes/s2').update({
      'conductor.nombre': 'Nuevo', updatedAt: FieldValue.serverTimestamp(),
    }));
  });

  test('el dueño tampoco la cambia', async () => {
    await assertFails(como(env, CLIENTE).doc('solicitudes/s2').update({ 'conductor.foto': 'https://otra.jpg' }));
  });

  test('antes de la entrada en vigor, el asignado la cambia como hoy', async () => {
    await sembrarComision(env, { entradaEnVigor: null });
    await assertSucceeds(como(env, CONDUCTOR).doc('solicitudes/s2').update({
      'conductor.foto': 'https://otra.jpg', updatedAt: FieldValue.serverTimestamp(),
    }));
  });
});

describe('transiciones de estado (RF-37, CA-24)', () => {
  beforeEach(async () => {
    await sembrarComision(env);
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
  });

  async function cambio(uid, de, a, extra = {}) {
    const datos = de === 'buscando' || de === 'programada'
      ? solicitud({ estado: de })
      : solicitud({ estado: de, conductorId: CONDUCTOR });
    await sembrar(env, 'solicitudes/t', datos);
    return como(env, uid).doc('solicitudes/t').set(
      { estado: a, updatedAt: FieldValue.serverTimestamp(), ...extra }, { merge: true },
    );
  }

  const permitidas = [
    ['conductor', 'asignado', 'en espera'],
    ['dueño', 'en espera', 'en camino'],
    ['conductor', 'en camino', 'en ruta'],
    ['conductor', 'en ruta', 'completado'],
    ['conductor', 'en espera', 'sin respuesta'],
    ['dueño', 'buscando', 'buscando'],
    ['dueño', 'buscando', 'cancelado'],
    ['dueño', 'programada', 'cancelado'],
    ['dueño', 'buscando', 'cancelado', { cancelledBy: 'cliente' }],
    ...['asignado', 'en espera', 'en camino', 'en ruta'].flatMap((de) => [
      ['dueño', de, 'cancelado', { cancelledBy: 'cliente' }],
      ['conductor', de, 'cancelado', { cancelledBy: 'conductor' }],
    ]),
  ];
  const rechazadas = [
    ['dueño', 'buscando', 'en ruta'],
    ['dueño', 'buscando', 'completado'],
    ['dueño', 'buscando', 'en espera'],
    ['dueño', 'buscando', 'asignado'],
    ['dueño', 'asignado', 'completado'],
    ['dueño', 'en ruta', 'completado'],
    ['dueño', 'asignado', 'en espera'],
    ['dueño', 'en camino', 'en ruta'],
    ['dueño', 'en espera', 'sin respuesta'],
    ['dueño', 'asignado', 'buscando'],
    ['conductor', 'asignado', 'completado'],
    ['conductor', 'asignado', 'en ruta'],
    ['conductor', 'en espera', 'en ruta'],
    ['conductor', 'en espera', 'en camino'],
    ['conductor', 'en camino', 'sin respuesta'],
    ['conductor', 'asignado', 'sin respuesta'],
    ['conductor', 'en ruta', 'sin respuesta'],
    ['dueño', 'buscando', 'cancelado', { cancelledBy: 'conductor' }],
    ['dueño', 'en ruta', 'cancelado', { cancelledBy: 'conductor' }],
    ['conductor', 'en ruta', 'cancelado', { cancelledBy: 'cliente' }],
    ['dueño', 'asignado', 'cancelado'],
    ['conductor', 'asignado', 'cancelado'],
    ['conductor', 'asignado', 'assigned'],
    ['conductor', 'en ruta', 'completed'],
    ['conductor', 'en ruta', 'en_ruta'],
    ['dueño', 'buscando', 'canceled'],
  ];

  const uidDe = (quien) => (quien === 'dueño' ? CLIENTE : CONDUCTOR);
  for (const [quien, de, a, extra] of permitidas) {
    test(`${quien}: ${de} → ${a}${extra ? ` (${extra.cancelledBy})` : ''}`, async () => {
      await assertSucceeds(cambio(uidDe(quien), de, a, extra));
    });
  }
  for (const [quien, de, a, extra] of rechazadas) {
    test(`NO ${quien}: ${de} → ${a}${extra ? ` (${extra.cancelledBy})` : ''}`, async () => {
      await assertFails(cambio(uidDe(quien), de, a, extra));
    });
  }

  test('el conductor asignado sigue terminando su viaje aunque pierda el nivel (002 RF-4)', async () => {
    await sembrarEstado(env, CONDUCTOR, { identidad: 'sin_validar' });
    await assertSucceeds(cambio(CONDUCTOR, 'en ruta', 'completado', {
      completedAt: FieldValue.serverTimestamp(),
      'fecha de terminacion': FieldValue.serverTimestamp(),
    }));
  });
});

describe('colecciones del servidor (RF-34, RF-36; 002 RF-33)', () => {
  beforeEach(async () => {
    await sembrarComision(env);
    await sembrarEstado(env, CONDUCTOR, { ...VALIDADO, saldo: 4000 });
    await sembrar(env, `conductores_estado/${CONDUCTOR}/movimientos/comision_s1`, { tipo: 'comision', monto: -600 });
    await sembrar(env, `conductores_estado/${CONDUCTOR}/decisiones/d1`, { decision: 'aprobada' });
    await sembrar(env, 'recargas/R1', { conductorId: CONDUCTOR, saldo: 10000, estado: 'pendiente' });
  });

  test('config/comision: la lee cualquiera con sesión, nadie la escribe', async () => {
    await assertSucceeds(como(env, CLIENTE).doc('config/comision').get());
    await assertFails(comoAnonimo(env).doc('config/comision').get());
    for (const uid of [ADMIN, CONDUCTOR]) {
      const db = como(env, uid);
      await assertFails(db.doc('config/comision').update({ entradaEnVigor: new Date() }));
      await assertFails(db.doc('config/comision').delete());
      await assertFails(db.doc('config/otra').set({ x: 1 }));
    }
  });

  const privados = [
    `conductores_estado/${CONDUCTOR}`,
    `conductores_estado/${CONDUCTOR}/movimientos/comision_s1`,
    `conductores_estado/${CONDUCTOR}/decisiones/d1`,
    'recargas/R1',
  ];

  for (const ruta of privados) {
    test(`${ruta}: lo leen el dueño y un admin; nadie lo escribe`, async () => {
      await assertSucceeds(como(env, CONDUCTOR).doc(ruta).get());
      await assertSucceeds(como(env, ADMIN).doc(ruta).get());
      await assertFails(como(env, OTRO_CONDUCTOR).doc(ruta).get());
      await assertFails(como(env, CLIENTE).doc(ruta).get());
      for (const uid of [CONDUCTOR, ADMIN]) {
        const db = como(env, uid);
        await assertFails(db.doc(ruta).set({ saldo: 999999, identidad: 'validada' }, { merge: true }));
        await assertFails(db.doc(ruta).delete());
      }
    });
  }

  test('el conductor no crea su estado, ni movimientos, ni recargas', async () => {
    const db = como(env, OTRO_CONDUCTOR);
    await assertFails(db.doc(`conductores_estado/${OTRO_CONDUCTOR}`).set({ identidad: 'validada', saldo: 50000 }));
    await assertFails(db.doc(`conductores_estado/${OTRO_CONDUCTOR}/movimientos/m`).set({ monto: 50000 }));
    await assertFails(db.doc('recargas/R2').set({ conductorId: OTRO_CONDUCTOR, estado: 'aprobada' }));
  });

  test('consultas: el conductor sus movimientos y recargas; el admin, por revisar', async () => {
    await assertSucceeds(como(env, CONDUCTOR).collection(`conductores_estado/${CONDUCTOR}/movimientos`).get());
    await assertSucceeds(
      como(env, CONDUCTOR).collection('recargas').where('conductorId', '==', CONDUCTOR).get(),
    );
    await assertFails(como(env, CONDUCTOR).collection('recargas').get());
    await assertSucceeds(
      como(env, ADMIN).collection('conductores_estado').where('identidad', '==', 'en_revision').get(),
    );
    await assertFails(
      como(env, CONDUCTOR).collection('conductores_estado').where('identidad', '==', 'en_revision').get(),
    );
  });
});
