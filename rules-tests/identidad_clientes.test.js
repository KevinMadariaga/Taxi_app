// Spec 004: validación de identidad del cliente (RF-1, RF-4, RF-6, RF-19,
// RF-26, RF-30; CA-1, CA-10, CA-13, CA-15, CA-24). La llave es
// `config/clientes.exigirIdentidad`; sin el documento, apagada.

import { test, describe, before, after, beforeEach } from 'node:test';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import {
  crearEntorno, sembrarActores, sembrar, sembrarEstado, sembrarComision, como, solicitud,
  assertFails, assertSucceeds,
  CLIENTE, CONDUCTOR, ADMIN,
} from './helpers.js';

const HORA = 60 * 60 * 1000;
const ACTIVADO = new Date(Date.UTC(2026, 11, 1));
const { FieldValue } = firebase.firestore;

let env;
before(async () => { env = await crearEntorno(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await sembrarActores(env);
});

const llave = (exigirIdentidad) => sembrar(env, 'config/clientes', { exigirIdentidad });
const identidad = (valor) => sembrarEstado(env, CLIENTE, { identidad: valor });

// Las mismas claves que escribe hoy `TripRequestFirestoreService.create` (y
// las versiones publicadas): la 004 no cambia el formato.
function deLaApp({ programada = false } = {}) {
  return {
    cliente: {
      id: CLIENTE, nombre: 'Kevin', foto: null,
      ubicacion: { lat: 8.24, lng: -73.35, direccion: 'Calle 1' },
    },
    origen: { lat: 8.24, lng: -73.35, address: 'Calle 1', title: 'Calle 1' },
    ubicacion_inicial: new firebase.firestore.GeoPoint(8.24, -73.35),
    destino: { direccion: 'Calle 9', lat: 8.25, lng: -73.36 },
    estado: programada ? 'programada' : 'buscando',
    ...(programada ? { programadaPara: new Date(Date.now() + HORA), avisarAlEncontrar: true } : {}),
    tipoVehiculo: 'carro',
    metodoPago: 'efectivo',
    comentario: '',
    valorServicioPropuesto: 8000,
    estadoContraoferta: 'sin_contraoferta',
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
    tarifa: { total: 8000, propuestaCliente: 8000 },
    contraoferta: { estado: 'sin_contraoferta', valor: null },
  };
}

const crear = (datos) => como(env, CLIENTE).collection('solicitudes').add(datos);
const crearAmbas = async (esperar) => {
  await esperar(crear(deLaApp()));
  await esperar(crear(deLaApp({ programada: true })));
};

const SIN_VALIDAR = [null, 'sin_validar', 'en_revision', 'rechazada', 'bloqueada'];

describe('crear una solicitud (RF-4, RF-30; CA-1)', () => {
  test('sin config/clientes: cualquiera crea, para ahora y programada', async () => {
    for (const estado of SIN_VALIDAR) {
      if (estado) await identidad(estado);
      await crearAmbas(assertSucceeds);
    }
  });

  test('con la llave apagada: cualquiera crea', async () => {
    await llave(false);
    for (const estado of SIN_VALIDAR) {
      if (estado) await identidad(estado);
      await crearAmbas(assertSucceeds);
    }
  });

  for (const estado of SIN_VALIDAR) {
    test(`llave encendida, identidad ${estado ?? 'sin documento'}: no crea`, async () => {
      await llave(true);
      if (estado) await identidad(estado);
      await crearAmbas(assertFails);
    });
  }

  test('llave encendida y validada: crea, aunque no esté activada como conductor', async () => {
    await llave(true);
    await identidad('validada');
    await crearAmbas(assertSucceeds);
  });

  test('versiones viejas: la forma mínima de siempre, con las mismas reglas', async () => {
    await assertSucceeds(crear(solicitud()));
    await llave(true);
    await assertFails(crear(solicitud()));
    await identidad('validada');
    await assertSucceeds(crear(solicitud()));
  });

  test('la llave no exime de lo de hoy: a nombre de otro o ya asignada, no', async () => {
    await llave(true);
    await identidad('validada');
    await assertFails(crear({ ...deLaApp(), cliente: { id: 'otro' } }));
    await assertFails(crear({ ...deLaApp(), estado: 'asignado' }));
  });
});

describe('una abierta del dueño sin validar con la llave encendida (RF-4, RF-6; CA-1)', () => {
  const ref = (id = 's1') => como(env, CLIENTE).doc(`solicitudes/${id}`);
  const conOferta = {
    contraoferta: { estado: 'pendiente_cliente', valor: 9000, conductor: { id: CONDUCTOR } },
    contraofertas: { [CONDUCTOR]: { estado: 'pendiente_cliente', valor: 9000, conductor: { id: CONDUCTOR } } },
  };

  beforeEach(async () => {
    await sembrar(env, 'solicitudes/s1', { ...deLaApp(), createdAt: new Date(), updatedAt: new Date() });
    await sembrar(env, 'solicitudes/p1', {
      ...deLaApp({ programada: true }), createdAt: new Date(), updatedAt: new Date(),
    });
    await llave(true);
    await identidad('en_revision');
  });

  test('cambia la oferta, cancela y acepta una contraoferta como hoy', async () => {
    await assertSucceeds(ref().set({
      valorServicioPropuesto: 10000, tarifa: { total: 10000, propuestaCliente: 10000 },
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true }));
    await assertSucceeds(ref('p1').update({ estado: 'cancelado', cancelledBy: 'cliente' }));
    await sembrar(env, 'solicitudes/s2', { ...deLaApp(), ...conOferta });
    await assertSucceeds(ref('s2').update({
      estado: 'asignado', conductor: { id: CONDUCTOR },
      tarifa: { total: 9000, propuestaCliente: 8000 }, valorServicioPropuesto: 9000,
    }));
  });

  test('no cambia origen, destino, ubicación inicial, cliente.ubicacion ni la hora', async () => {
    await assertFails(ref().update({ destino: { direccion: 'Otra', lat: 8.3, lng: -73.4 } }));
    await assertFails(ref().update({ origen: { lat: 8.3, lng: -73.4, address: 'Otra', title: 'Otra' } }));
    await assertFails(ref().update({ ubicacion_inicial: new firebase.firestore.GeoPoint(8.3, -73.4) }));
    await assertFails(ref().update({ 'cliente.ubicacion': { lat: 8.3, lng: -73.4, direccion: 'Otra' } }));
    await assertFails(ref('p1').update({ programadaPara: new Date(Date.now() + 2 * HORA) }));
    await assertFails(ref('p1').update({ destino: { direccion: 'Otra', lat: 8.3, lng: -73.4 } }));
  });

  test('otros datos de cliente sí (token de la llegada en vivo)', async () => {
    await assertSucceeds(ref().update({ 'cliente.liveActivityToken': 'tok' }));
  });

  test('validado, o con la llave apagada, cambia el destino como hoy', async () => {
    const destino = { destino: { direccion: 'Otra', lat: 8.3, lng: -73.4 } };
    await identidad('validada');
    await assertSucceeds(ref().update(destino));
    await identidad('en_revision');
    await llave(false);
    await assertSucceeds(ref('p1').update({ programadaPara: new Date(Date.now() + 2 * HORA) }));
  });

  test('en un viaje ya asignado no se bloquea nada (RF-6)', async () => {
    await sembrar(env, 'solicitudes/v1', { ...deLaApp(), estado: 'en camino', conductor: { id: CONDUCTOR } });
    await assertSucceeds(ref('v1').update({ destino: { direccion: 'Otra', lat: 8.3, lng: -73.4 } }));
  });

  test('califica un viaje terminado', async () => {
    await sembrar(env, 'solicitudes/t1', { ...deLaApp(), estado: 'completado', conductor: { id: CONDUCTOR } });
    await assertSucceeds(ref('t1').update({ calificacion: 5, comentarioCalificacion: 'bien' }));
  });
});

describe('presupuesto de lecturas (plan 004, sección 5; R-2)', () => {
  test('peor caso, 9 de 10: comisión, asignación vieja, llave e identidad', async () => {
    // config/comision sin fechas (2), aceptar contraoferta en la rama de hoy
    // (membresía 1 + pausa 2), cambiar el destino (llave 2 + identidad 2).
    await sembrarComision(env, { entradaEnVigor: null });
    await sembrar(env, `sanciones_conductores/${CONDUCTOR}`, { bloqueadoHasta: new Date(Date.now() - HORA) });
    await sembrar(env, 'solicitudes/s1', {
      ...deLaApp(), createdAt: new Date(), updatedAt: new Date(),
      contraoferta: { estado: 'pendiente_cliente', valor: 9000, conductor: { id: CONDUCTOR } },
    });
    await llave(true);
    await identidad('validada');
    await assertSucceeds(como(env, CLIENTE).doc('solicitudes/s1').update({
      estado: 'asignado', conductor: { id: CONDUCTOR },
      destino: { direccion: 'Otra', lat: 8.3, lng: -73.4 },
    }));
  });
});

describe('activación al recibir y aceptar (RF-19; CA-10)', () => {
  const asignarse = () => como(env, CONDUCTOR).doc('solicitudes/s1').update({
    estado: 'asignado', conductor: { id: CONDUCTOR }, updatedAt: FieldValue.serverTimestamp(),
  });

  test('desde el fin de la membresía, validado sin activar no se asigna; activado, sí', async () => {
    await sembrarComision(env, { entradaEnVigor: null, finMembresia: new Date(Date.now() - HORA) });
    await sembrar(env, 'solicitudes/s1', solicitud());
    await sembrarEstado(env, CONDUCTOR, { identidad: 'validada', saldo: 0 });
    await assertFails(asignarse());
    await sembrarEstado(env, CONDUCTOR, { identidad: 'validada', activadoEn: null, saldo: 0 });
    await assertFails(asignarse());
    await sembrarEstado(env, CONDUCTOR, { identidad: 'validada', activadoEn: ACTIVADO, saldo: 0 });
    await assertSucceeds(asignarse());
  });

  test('desde la entrada en vigor, validado sin activar no lee las abiertas ni aparece', async () => {
    await sembrarComision(env);
    await sembrar(env, 'solicitudes/s1', solicitud());
    await sembrarEstado(env, CONDUCTOR, { identidad: 'validada', saldo: 50000 });
    const db = como(env, CONDUCTOR);
    await assertFails(db.doc('solicitudes/s1').get());
    await assertFails(db.doc(`conductores_conectados/${CONDUCTOR}`).set({ ubicacion: { lat: 8.2, lng: -73.3 } }));
  });
});

describe('la llave y la activación solo las escribe el servidor (CA-13, CA-15, CA-24)', () => {
  test('cualquiera con sesión lee config/clientes; nadie lo escribe, tampoco un admin', async () => {
    await llave(false);
    await assertSucceeds(como(env, CLIENTE).doc('config/clientes').get());
    for (const uid of [CLIENTE, CONDUCTOR, ADMIN]) {
      const db = como(env, uid);
      await assertFails(db.doc('config/clientes').set({ exigirIdentidad: true }));
      await assertFails(db.doc('config/clientes').update({ exigirIdentidad: true }));
      await assertFails(db.doc('config/clientes').delete());
    }
  });

  test('ni el dueño ni un admin ponen o quitan activadoEn', async () => {
    await sembrarEstado(env, CLIENTE, { identidad: 'validada' });
    await sembrarEstado(env, CONDUCTOR, { identidad: 'validada', activadoEn: ACTIVADO });
    for (const uid of [CLIENTE, ADMIN]) {
      await assertFails(como(env, uid).doc(`conductores_estado/${CLIENTE}`)
        .set({ activadoEn: new Date() }, { merge: true }));
    }
    for (const uid of [CONDUCTOR, ADMIN]) {
      await assertFails(como(env, uid).doc(`conductores_estado/${CONDUCTOR}`).update({ activadoEn: null }));
    }
  });
});
