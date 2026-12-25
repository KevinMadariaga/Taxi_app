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
const configDe = (caso) => (caso.opciones && caso.opciones.config) || {};
// Validado y activado: lo que pide `estadoPuedeRecibir` desde 004-T4.
const VALIDADO = { identidad: 'validada', activadoEn: new Date(Date.UTC(2026, 11, 1)), saldo: 0 };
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

  // Tabla compartida con `functions/condicion_conductor.js` (D-3), con su
  // `config/comision` (la exigencia de tarjeta, 004 D-22).
  for (const caso of CASOS) {
    test(`CASOS: ${caso.nombre} → ${caso.recibir ? 'recibe' : 'no recibe'}`, async () => {
      await sembrarComision(env, configDe(caso));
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

describe('vehículo del conductor en la solicitud (004)', () => {
  const CLAVES = ['placa', 'placaVehiculo', 'vehiclePlate', 'placa_auto', 'fotoVehiculo', 'foto_carro',
    'vehiclePhotoUrl', 'fotoAuto', 'modeloVehiculo'];
  const cambiar = (uid, cambios) => como(env, uid).doc('solicitudes/s2').update({
    ...cambios, updatedAt: FieldValue.serverTimestamp(),
  });
  beforeEach(async () => {
    await sembrarEstado(env, CONDUCTOR, { ...VALIDADO, tarjetaEnUso: true });
    await sembrar(env, 'solicitudes/s2', {
      ...solicitud({ estado: 'en ruta' }),
      conductor: { id: CONDUCTOR, nombre: 'Ana', placa: 'ABC123', fotoVehiculo: 'https://carro.jpg', modeloVehiculo: 'Spark' },
    });
  });

  for (const [fase, config] of [
    ['con la tarjeta exigida, antes de terminar membresías', { entradaEnVigor: null, exigirTarjeta: true }],
    ['con la tarjeta exigida, tras terminar membresías',
      { entradaEnVigor: null, finMembresia: new Date(Date.now() - HORA), exigirTarjeta: true }],
    ['desde la entrada en vigor', {}],
  ]) {
    test(`${fase}: el asignado no cambia placa, foto ni modelo; lo demás sí`, async () => {
      await sembrarComision(env, config);
      for (const clave of CLAVES) await assertFails(cambiar(CONDUCTOR, { [`conductor.${clave}`]: 'XYZ999' }));
      await assertFails(cambiar(CONDUCTOR, { 'conductor.placa': FieldValue.delete() }));
      await assertFails(cambiar(CLIENTE, { 'conductor.placa': 'XYZ999' }));
      await assertSucceeds(cambiar(CONDUCTOR, {
        'conductor.nombre': 'Ana Díaz', 'conductor.colorVehiculo': 'Rojo', 'conductor.lat': 8.2, 'conductor.lng': -73.3,
      }));
      await assertSucceeds(cambiar(CONDUCTOR, { estado: 'completado' }));
    });
  }

  test('sin ninguna de las dos, como hoy', async () => {
    await sembrarComision(env, { entradaEnVigor: null });
    await assertSucceeds(cambiar(CONDUCTOR, { 'conductor.placa': 'XYZ999' }));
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

// ---------------------------------------------------------------------------
// Rama vieja desde el fin de la membresía (001 RF-71, RF-72, D-7b; 002 RF-3,
// RF-4, RF-44, RF-46). Las versiones viejas asignan y contraofertan escribiendo
// la solicitud: desde `finMembresia` la membresía deja de contar y se exige la
// identidad validada, sin deshabilitar ni pausa (de `conductores_estado`).
// Payloads: los de 1.0.7 a 1.0.12 (`InicioConductorViewModel` y
// `BuscandoTaxiViewModel`, revisados en git).
// ---------------------------------------------------------------------------
const FIN = { entradaEnVigor: null, finMembresia: new Date(Date.now() - HORA) };

/** `aceptarSolicitud` de la versión vieja del conductor. */
const asignarse = (uid, vehiculo = {}) => como(env, uid).doc('solicitudes/s1').update({
  estado: 'asignado',
  conductor: { id: uid, nombre: 'Conductor', ...vehiculo },
  estadoContraoferta: 'sin_contraoferta',
  contraoferta: { estado: 'sin_contraoferta', updatedAt: FieldValue.serverTimestamp() },
  'fecha de aceptacion conductor': FieldValue.serverTimestamp(),
  updatedAt: FieldValue.serverTimestamp(),
});

const ofertaDe = (uid, valor = 15000) => ({
  estado: 'pendiente_cliente', valor, conductor: { id: uid, nombre: 'Conductor' },
});

/** `enviarContraoferta` de la versión vieja del conductor. */
const contraofertar = (uid) => {
  const oferta = { ...ofertaDe(uid), createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() };
  return como(env, uid).doc('solicitudes/s1').set({
    estado: 'buscando', estadoContraoferta: 'pendiente_cliente',
    updatedAt: FieldValue.serverTimestamp(),
    contraoferta: oferta, contraofertas: { [uid]: oferta },
  }, { merge: true });
};

/** `aceptarContraofertaDeConductor` de la versión vieja del cliente. */
const aceptarOferta = (uid, valor = 15000, extra = {}) => como(env, CLIENTE).doc('solicitudes/s1').set({
  estado: 'asignado',
  conductor: { id: uid, nombre: 'Conductor' },
  valorServicioPropuesto: valor,
  estadoContraoferta: 'aceptada_cliente',
  updatedAt: FieldValue.serverTimestamp(),
  fechaAceptacionContraoferta: FieldValue.serverTimestamp(),
  tarifa: { total: valor, propuestaCliente: valor, updatedAt: FieldValue.serverTimestamp() },
  contraoferta: { ...ofertaDe(uid, valor), estado: 'aceptada_cliente', respondedAt: FieldValue.serverTimestamp() },
  contraofertas: FieldValue.delete(),
  ...extra,
}, { merge: true });

const NO_PUEDEN = [
  ['sin documento de estado', null],
  ...['sin_validar', 'en_revision', 'rechazada', 'bloqueada'].map((identidad) => [identidad, { identidad }]),
  ['validado deshabilitado', { ...VALIDADO, deshabilitado: true }],
  ['validado en pausa', { ...VALIDADO, pausadoHasta: new Date(Date.now() + HORA) }],
];

describe('rama vieja antes del fin de la membresía: exactamente como hoy (CA-47)', () => {
  beforeEach(async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await sembrarEstado(env, OTRO_CONDUCTOR, VALIDADO);
  });

  for (const [nombre, sembrarConfig] of [
    ['sin config/comision', async () => {}],
    ['config/comision sin fechas', () => sembrarComision(env, { entradaEnVigor: null })],
    ['fin de la membresía en el futuro', () => sembrarComision(env, {
      entradaEnVigor: null, finMembresia: new Date(Date.now() + HORA),
    })],
  ]) {
    test(`${nombre}: con membresía se asigna; validado sin membresía, no`, async () => {
      await sembrarConfig();
      await assertSucceeds(asignarse(CONDUCTOR));
      await sembrar(env, 'solicitudes/s1', solicitud());
      await assertFails(asignarse(OTRO_CONDUCTOR));
    });
  }

  test('peor caso de hoy (perfil, membresía y pausa vencida): 8 lecturas, se permite', async () => {
    await sembrarComision(env, { entradaEnVigor: null });
    await sembrar(env, `sanciones_conductores/${CONDUCTOR}`, { bloqueadoHasta: new Date(Date.now() - HORA) });
    await assertSucceeds(asignarse(CONDUCTOR));
  });

  test('sin validar todavía contraoferta; el cliente ya no lo pone directo en `en ruta`', async () => {
    await sembrarComision(env, { entradaEnVigor: null });
    await assertSucceeds(contraofertar(CONDUCTOR));
    // Ninguna versión lo hace: servía para calificar sin viaje.
    await assertFails(como(env, CLIENTE).doc('solicitudes/s1').update({
      estado: 'en ruta', conductor: { id: CONDUCTOR },
    }));
  });
});

describe('rama vieja desde el fin de la membresía (RF-71, D-7b; 002 CA-29, CA-31)', () => {
  beforeEach(async () => {
    await sembrarComision(env, FIN);
    await sembrar(env, 'solicitudes/s1', solicitud());
  });

  for (const [nombre, estado] of NO_PUEDEN) {
    test(`${nombre} (con membresía): no se asigna ni contraoferta`, async () => {
      if (estado) await sembrarEstado(env, CONDUCTOR, estado);
      await assertFails(asignarse(CONDUCTOR));
      await assertFails(contraofertar(CONDUCTOR));
    });
  }

  test('validado sin membresía y con saldo $0: se asigna y contraoferta (6 lecturas)', async () => {
    await sembrarEstado(env, OTRO_CONDUCTOR, VALIDADO);
    await assertSucceeds(contraofertar(OTRO_CONDUCTOR));
    await assertSucceeds(asignarse(OTRO_CONDUCTOR));
  });

  test('validado con membresía también', async () => {
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    await assertSucceeds(asignarse(CONDUCTOR));
  });

  test('validado: al asignarse no cambia el valor ni pone a otro', async () => {
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    await sembrarEstado(env, OTRO_CONDUCTOR, VALIDADO);
    const db = como(env, CONDUCTOR);
    await assertFails(db.doc('solicitudes/s1').update({
      estado: 'asignado', conductor: { id: CONDUCTOR }, tarifa: { total: 50000 },
    }));
    await assertFails(db.doc('solicitudes/s1').update({
      estado: 'asignado', conductor: { id: OTRO_CONDUCTOR },
    }));
  });

  test('sin validar sigue leyendo las abiertas, sumando vistas y publicando presencia', async () => {
    await assertSucceeds(leerAbierta(CONDUCTOR));
    await assertSucceeds(como(env, CONDUCTOR).doc('solicitudes/s1').update({ vistasConductores: 1 }));
    await assertSucceeds(publicarPresencia(CONDUCTOR));
  });

  test('un admin lee una abierta (5 lecturas)', async () => {
    await assertSucceeds(como(env, ADMIN).doc('solicitudes/s1').get());
  });

  test('con solo la entrada en vigor tampoco se asigna ni contraoferta (lo hace el servidor)', async () => {
    await sembrarComision(env);
    for (const estado of [null, VALIDADO]) {
      if (estado) await sembrarEstado(env, CONDUCTOR, estado);
      await assertFails(asignarse(CONDUCTOR));
      await assertFails(contraofertar(CONDUCTOR));
    }
  });

  // Tabla compartida con `functions/condicion_conductor.js` (columna `recibir`).
  for (const caso of CASOS) {
    test(`CASOS: ${caso.nombre} → ${caso.recibir ? 'se asigna' : 'no se asigna'}`, async () => {
      await sembrarComision(env, { ...FIN, ...configDe(caso) });
      const estado = caso.estado(Date.now());
      if (estado) await sembrarEstado(env, OTRO_CONDUCTOR, estado);
      await (caso.recibir ? assertSucceeds : assertFails)(asignarse(OTRO_CONDUCTOR));
    });
  }
});

describe('cliente con la versión vieja que acepta una contraoferta, desde el fin de la membresía', () => {
  beforeEach(async () => {
    await sembrarComision(env, FIN);
    await sembrarEstado(env, OTRO_CONDUCTOR, VALIDADO);
    await sembrar(env, 'solicitudes/s1', {
      ...solicitud(), contraoferta: ofertaDe(OTRO_CONDUCTOR),
      contraofertas: { [OTRO_CONDUCTOR]: ofertaDe(OTRO_CONDUCTOR) },
    });
  });

  test('vigente, al valor de la oferta y de un validado sin membresía: se permite (4 lecturas)', async () => {
    await assertSucceeds(aceptarOferta(OTRO_CONDUCTOR));
  });

  test('con el valor distinto al de la oferta, no', async () => {
    await assertFails(aceptarOferta(OTRO_CONDUCTOR, 9000));
  });

  test('si el conductor ya no está validado, está deshabilitado o en pausa, no', async () => {
    for (const [, estado] of NO_PUEDEN) {
      if (estado) await sembrarEstado(env, OTRO_CONDUCTOR, estado);
      else await sembrar(env, `conductores_estado/${OTRO_CONDUCTOR}`, {});
      await assertFails(aceptarOferta(OTRO_CONDUCTOR));
    }
  });

  test('con la oferta retirada o ya no pendiente, no', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(aceptarOferta(OTRO_CONDUCTOR));
    await sembrar(env, 'solicitudes/s1', {
      ...solicitud(),
      contraofertas: { [OTRO_CONDUCTOR]: { ...ofertaDe(OTRO_CONDUCTOR), estado: 'rechazada_cliente' } },
    });
    await assertFails(aceptarOferta(OTRO_CONDUCTOR));
  });

  test('a un conductor que no ofertó, no', async () => {
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    await assertFails(aceptarOferta(CONDUCTOR));
  });

  test('`aceptarContraoferta` legacy (solo el campo `contraoferta`): mismas condiciones', async () => {
    const legado = () => como(env, CLIENTE).doc('solicitudes/s1').set({
      estado: 'asignado', valorServicioPropuesto: 15000, estadoContraoferta: 'aceptada_cliente',
      updatedAt: FieldValue.serverTimestamp(), fechaAceptacionContraoferta: FieldValue.serverTimestamp(),
      tarifa: { total: 15000, propuestaCliente: 15000, updatedAt: FieldValue.serverTimestamp() },
      contraoferta: { ...ofertaDe(OTRO_CONDUCTOR), estado: 'aceptada_cliente' },
      conductor: { id: OTRO_CONDUCTOR, nombre: 'Conductor' },
    }, { merge: true });
    await sembrar(env, 'solicitudes/s1', { ...solicitud(), contraoferta: ofertaDe(OTRO_CONDUCTOR) });
    await assertSucceeds(legado());
    await sembrar(env, 'solicitudes/s1', { ...solicitud(), contraoferta: ofertaDe(OTRO_CONDUCTOR) });
    await sembrarEstado(env, OTRO_CONDUCTOR, { identidad: 'en_revision' });
    await assertFails(legado());
  });

  test('no pone un conductor pasando la abierta a `en ruta` u otro estado, ni a un validado', async () => {
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    const db = como(env, CLIENTE);
    for (const estado of ['en ruta', 'en camino', 'completado', 'buscando']) {
      for (const uid of [CONDUCTOR, OTRO_CONDUCTOR]) {
        await assertFails(db.doc('solicitudes/s1').update({ estado, conductor: { id: uid } }));
      }
    }
  });

  test('sigue rechazando y cambiando la oferta como hoy', async () => {
    const db = como(env, CLIENTE);
    await assertSucceeds(db.doc('solicitudes/s1').update({
      [`contraofertas.${OTRO_CONDUCTOR}`]: FieldValue.delete(),
      'contraoferta.estado': 'rechazada_cliente',
    }));
    await assertSucceeds(db.doc('solicitudes/s1').set({
      valorServicioPropuesto: 9000, estado: 'buscando', estadoContraoferta: 'sin_contraoferta',
      tarifa: { total: 9000, propuestaCliente: 9000 },
      contraoferta: { estado: 'sin_contraoferta', valor: null }, contraofertas: FieldValue.delete(),
    }, { merge: true }));
  });
});

// El dueño no inventa una contraoferta a nombre de un conductor validado para
// después aceptarla (decisión 4 de 001-T15, 2026-12-22). Ninguna versión
// publicada del cliente (1.0.7 a 1.0.13) agrega ni cambia una contraoferta:
// solo las borra, marca la legacy `rechazada_cliente`/`sin_contraoferta` (con
// `valor: null`) o la acepta.
describe('desde el fin de la membresía, el dueño no inventa contraofertas', () => {
  const real = ofertaDe(OTRO_CONDUCTOR);
  const falsa = ofertaDe(CONDUCTOR, 50000);

  beforeEach(async () => {
    await sembrarComision(env, FIN);
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    await sembrarEstado(env, OTRO_CONDUCTOR, VALIDADO);
    await sembrar(env, 'solicitudes/s1', {
      ...solicitud(), contraoferta: real, contraofertas: { [OTRO_CONDUCTOR]: real },
    });
  });

  const escribe = (cambios) => como(env, CLIENTE).doc('solicitudes/s1').update(cambios);

  test('no agrega una contraoferta a nombre de otro, ni con `set` merge', async () => {
    await assertFails(escribe({ [`contraofertas.${CONDUCTOR}`]: falsa }));
    await assertFails(como(env, CLIENTE).doc('solicitudes/s1').set({
      estadoContraoferta: 'pendiente_cliente', contraofertas: { [CONDUCTOR]: falsa },
    }, { merge: true }));
  });

  test('no escribe la `contraoferta` legacy a nombre de otro, ni su valor o su conductor', async () => {
    await assertFails(escribe({ contraoferta: falsa }));
    await assertFails(escribe({ 'contraoferta.conductor': { id: CONDUCTOR } }));
    await assertFails(escribe({ 'contraoferta.valor': 50000 }));
  });

  test('no cambia el valor ni el estado de una existente', async () => {
    await assertFails(escribe({ [`contraofertas.${OTRO_CONDUCTOR}.valor`]: 50000 }));
    await assertFails(escribe({ [`contraofertas.${OTRO_CONDUCTOR}.estado`]: 'rechazada_cliente' }));
  });

  test('no revive una legacy rechazada', async () => {
    await sembrar(env, 'solicitudes/s1', {
      ...solicitud(), contraoferta: { ...real, estado: 'rechazada_cliente' },
    });
    await assertFails(escribe({ 'contraoferta.estado': 'pendiente_cliente' }));
  });

  test('no la agrega y la acepta en la misma escritura', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(como(env, CLIENTE).doc('solicitudes/s1').set({
      estado: 'asignado', conductor: falsa.conductor, valorServicioPropuesto: 50000,
      tarifa: { total: 50000, propuestaCliente: 50000 },
      contraoferta: { ...falsa, estado: 'aceptada_cliente' },
      contraofertas: { [CONDUCTOR]: falsa },
    }, { merge: true }));
    await assertFails(escribe({
      estado: 'asignado', conductor: falsa.conductor, valorServicioPropuesto: 50000,
      'tarifa.total': 50000, contraoferta: falsa,
    }));
  });

  test('sigue rechazando (las dos formas), cambiando la oferta y aceptando la vigente', async () => {
    const db = como(env, CLIENTE).doc('solicitudes/s1');
    await assertSucceeds(db.update({
      [`contraofertas.${OTRO_CONDUCTOR}`]: FieldValue.delete(),
      'contraoferta.estado': 'rechazada_cliente',
    }));
    await assertSucceeds(db.set({
      estado: 'buscando', estadoContraoferta: 'rechazada_cliente', updatedAt: FieldValue.serverTimestamp(),
      contraoferta: {
        estado: 'rechazada_cliente', respondedAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      },
    }, { merge: true }));
    await assertSucceeds(db.set({
      valorServicioPropuesto: 9000, estado: 'buscando', estadoContraoferta: 'sin_contraoferta',
      updatedAt: FieldValue.serverTimestamp(),
      tarifa: { total: 9000, propuestaCliente: 9000, updatedAt: FieldValue.serverTimestamp() },
      contraoferta: { estado: 'sin_contraoferta', valor: null, updatedAt: FieldValue.serverTimestamp() },
      contraofertas: FieldValue.delete(),
    }, { merge: true }));
    await sembrar(env, 'solicitudes/s1', {
      ...solicitud(), contraoferta: real, contraofertas: { [OTRO_CONDUCTOR]: real },
    });
    await assertSucceeds(aceptarOferta(OTRO_CONDUCTOR));
  });

  test('el conductor validado sigue contraofertando a su nombre', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertSucceeds(contraofertar(CONDUCTOR));
  });

  test('antes del fin de la membresía, todo como hoy (también la oferta falsa)', async () => {
    await sembrarComision(env, { entradaEnVigor: null });
    await assertSucceeds(escribe({ [`contraofertas.${CONDUCTOR}`]: falsa }));
    await assertSucceeds(escribe({ 'contraoferta.valor': 50000 }));
    await assertSucceeds(escribe({
      [`contraofertas.${OTRO_CONDUCTOR}`]: FieldValue.delete(),
      'contraoferta.estado': 'rechazada_cliente',
    }));
  });
});

describe('carrera ya asignada a un conductor sin validar, desde el fin de la membresía (002 CA-33)', () => {
  beforeEach(async () => {
    await sembrarComision(env, FIN);
    await sembrarEstado(env, CONDUCTOR, { identidad: 'sin_validar' });
  });

  const paso = async (uid, de, a, extra = {}) => {
    await sembrar(env, 'solicitudes/t', solicitud({ estado: de, conductorId: CONDUCTOR }));
    return como(env, uid).doc('solicitudes/t').set({ estado: a, ...extra }, { merge: true });
  };

  test('la lleva hasta completado, la cancela o la deja sin respuesta', async () => {
    await assertSucceeds(paso(CONDUCTOR, 'asignado', 'en espera'));
    await assertSucceeds(como(env, CONDUCTOR).doc('solicitudes/t').update({ 'conductor.ubicacion': { lat: 8.2, lng: -73.3 } }));
    await assertSucceeds(paso(CLIENTE, 'en espera', 'en camino'));
    await assertSucceeds(paso(CONDUCTOR, 'en camino', 'en ruta'));
    await assertSucceeds(paso(CONDUCTOR, 'en ruta', 'completado', {
      completedAt: FieldValue.serverTimestamp(), 'fecha de terminacion': FieldValue.serverTimestamp(),
    }));
    await assertSucceeds(paso(CONDUCTOR, 'en ruta', 'cancelado', { cancelledBy: 'conductor' }));
    await assertSucceeds(paso(CONDUCTOR, 'en espera', 'sin respuesta'));
  });

  test('después no acepta otra', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(asignarse(CONDUCTOR));
  });
});

test('nadie escribe `finMembresia` desde la app (CA-52)', async () => {
  await sembrarComision(env, { entradaEnVigor: null });
  for (const uid of [ADMIN, CONDUCTOR, CLIENTE]) {
    const db = como(env, uid);
    await assertFails(db.doc('config/comision').update({ finMembresia: new Date() }));
    await assertFails(db.doc('config/comision').set({ finMembresia: new Date() }, { merge: true }));
  }
});

// ---------------------------------------------------------------------------
// Tarjeta de propiedad (004 D-20, D-22; RF-19, RF-38; CA-10, CA-35). Con
// `config/comision.exigirTarjeta`, `puedeRecibir` exige además
// `conductores_estado.tarjetaEnUso`, sin lecturas nuevas: la exigencia viaja
// en el `config/comision` ya leído. La fase previa (rol) y la rama de la
// membresía no cambian.
// ---------------------------------------------------------------------------
describe('tarjeta del vehículo en uso (004 D-22)', () => {
  const EXIGE = { exigirTarjeta: true };
  const CON_TARJETA = { ...VALIDADO, tarjetaEnUso: true };
  const sumarVista = (uid) => como(env, uid).doc('solicitudes/s1').update({ vistasConductores: 1 });

  beforeEach(async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
  });

  test('fase previa con la exigencia: sin tarjeta ve las abiertas y publica presencia, pero no se asigna ni contraoferta', async () => {
    await sembrarComision(env, { ...FIN, ...EXIGE });
    await sembrarEstado(env, OTRO_CONDUCTOR, VALIDADO);
    await assertSucceeds(leerAbierta(OTRO_CONDUCTOR));
    await assertSucceeds(publicarPresencia(OTRO_CONDUCTOR));
    await assertFails(contraofertar(OTRO_CONDUCTOR));
    await assertFails(asignarse(OTRO_CONDUCTOR));
    await sembrarEstado(env, OTRO_CONDUCTOR, CON_TARJETA);
    await assertSucceeds(contraofertar(OTRO_CONDUCTOR));
    await assertSucceeds(asignarse(OTRO_CONDUCTOR));
  });

  test('fase previa con la exigencia: quien se asigna lleva el vehículo de su perfil', async () => {
    const vehiculo = { placa: 'ABC123', fotoVehiculo: 'https://carro.jpg', modeloVehiculo: 'Spark' };
    await sembrarComision(env, { ...FIN, ...EXIGE });
    await sembrarEstado(env, OTRO_CONDUCTOR, CON_TARJETA);
    await sembrar(env, `usuarios/${OTRO_CONDUCTOR}`, { rol: 'conductor', ...vehiculo });
    await assertFails(asignarse(OTRO_CONDUCTOR));
    await assertFails(asignarse(OTRO_CONDUCTOR, { ...vehiculo, placa: 'XYZ999' }));
    await assertFails(asignarse(OTRO_CONDUCTOR, { ...vehiculo, foto_carro: 'https://otra.jpg' }));
    await assertSucceeds(asignarse(OTRO_CONDUCTOR, vehiculo));
  });

  test('fase previa, antes del fin de la membresía: la tarjeta no cuenta (rama de hoy)', async () => {
    await sembrarComision(env, { entradaEnVigor: null, ...EXIGE });
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    await assertSucceeds(asignarse(CONDUCTOR));
  });

  test('tras el fin de la membresía, el cliente viejo no acepta la oferta de un conductor sin tarjeta', async () => {
    await sembrarComision(env, { ...FIN, ...EXIGE });
    await sembrarEstado(env, OTRO_CONDUCTOR, VALIDADO);
    await sembrar(env, 'solicitudes/s1', { ...solicitud(), contraoferta: ofertaDe(OTRO_CONDUCTOR) });
    await assertFails(aceptarOferta(OTRO_CONDUCTOR));
    await sembrarEstado(env, OTRO_CONDUCTOR, CON_TARJETA);
    await assertSucceeds(aceptarOferta(OTRO_CONDUCTOR));
  });

  test('desde la entrada en vigor: sin la marca no lee, no suma vistas ni aparece; con ella, sí (4 y 5 lecturas)', async () => {
    await sembrarComision(env, EXIGE);
    await sembrarEstado(env, CONDUCTOR, { ...VALIDADO, tarjetaEnUso: false });
    await assertFails(leerAbierta(CONDUCTOR));
    await assertFails(sumarVista(CONDUCTOR));
    await assertFails(publicarPresencia(CONDUCTOR));
    await sembrarEstado(env, CONDUCTOR, CON_TARJETA);
    await assertSucceeds(leerAbierta(CONDUCTOR));
    await assertSucceeds(sumarVista(CONDUCTOR));
    await assertSucceeds(publicarPresencia(CONDUCTOR));
    await assertSucceeds(como(env, ADMIN).doc('solicitudes/s1').get());
  });

  test('con la exigencia apagada o sin el campo, la marca no hace falta', async () => {
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    for (const config of [{ exigirTarjeta: false }, {}]) {
      await sembrarComision(env, config);
      await assertSucceeds(leerAbierta(CONDUCTOR));
      await assertSucceeds(publicarPresencia(CONDUCTOR));
    }
  });

  test('nadie escribe `tarjetas`, `tarjetaEnUso` ni la exigencia desde la app, tampoco un admin', async () => {
    await sembrarComision(env);
    await sembrarEstado(env, CONDUCTOR, VALIDADO);
    for (const uid of [CONDUCTOR, ADMIN, CLIENTE]) {
      const db = como(env, uid);
      await assertFails(db.doc(`conductores_estado/${CONDUCTOR}`).update({ tarjetaEnUso: true }));
      await assertFails(db.doc(`conductores_estado/${CONDUCTOR}`).set({
        tarjetas: { moto: { estado: 'aprobada', placa: 'ABC12D' } },
      }, { merge: true }));
      await assertFails(db.doc('config/comision').update({ exigirTarjeta: false }));
      await assertFails(db.doc('config/comision').set({ exigirTarjeta: false }, { merge: true }));
    }
    await assertFails(como(env, OTRO_CONDUCTOR).doc(`conductores_estado/${OTRO_CONDUCTOR}`).set({ tarjetaEnUso: true }));
  });

  test('peor caso con la exigencia encendida, 9 de 10: comisión, membresía, pausa, llave e identidad', async () => {
    // config/comision sin fechas (2), aceptar contraoferta en la rama de hoy
    // (membresía 1 + pausa 2), cambiar el destino (llave 2 + identidad 2).
    await sembrarComision(env, { entradaEnVigor: null, ...EXIGE });
    await sembrar(env, `sanciones_conductores/${CONDUCTOR}`, { bloqueadoHasta: new Date(Date.now() - HORA) });
    await sembrar(env, 'solicitudes/s1', { ...solicitud(), contraoferta: ofertaDe(CONDUCTOR) });
    await sembrar(env, 'config/clientes', { exigirIdentidad: true });
    await sembrarEstado(env, CLIENTE, { identidad: 'validada' });
    await assertSucceeds(aceptarOferta(CONDUCTOR, 15000, { destino: { direccion: 'Otra', lat: 8.3, lng: -73.4 } }));
  });

  test('lo mismo tras el fin de la membresía, con la tarjeta: 8 lecturas', async () => {
    await sembrarComision(env, { ...FIN, ...EXIGE });
    await sembrarEstado(env, OTRO_CONDUCTOR, CON_TARJETA);
    await sembrar(env, 'solicitudes/s1', { ...solicitud(), contraoferta: ofertaDe(OTRO_CONDUCTOR) });
    await sembrar(env, 'config/clientes', { exigirIdentidad: true });
    await sembrarEstado(env, CLIENTE, { identidad: 'validada' });
    await assertSucceeds(aceptarOferta(OTRO_CONDUCTOR, 15000, { destino: { direccion: 'Otra', lat: 8.3, lng: -73.4 } }));
  });
});
