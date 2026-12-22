// Reglas de la colección `solicitudes` — el corazón del producto.
//
// Contexto: en producción está desplegado un ruleset abierto
// (`allow read, write: if true`); el `firestore.rules` de este repo es la
// versión endurecida que NO se ha desplegado. Estas pruebas existen para poder
// desplegarla sabiendo que no rompe ningún acceso legítimo de la app.
//
// Cada caso corresponde a una operación real del código, anotada con el sitio
// que la ejecuta.

import { test, describe, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import {
  crearEntorno, sembrarActores, sembrar, como, comoAnonimo, solicitud,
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

describe('solicitudes — crear', () => {
  // SolicitudRepositoryImpl.crear
  test('el cliente crea su propia solicitud en buscando', async () => {
    const db = como(env, CLIENTE);
    await assertSucceeds(db.collection('solicitudes').add(solicitud()));
  });

  test('no se puede crear a nombre de otro cliente', async () => {
    const db = como(env, CLIENTE);
    await assertFails(
      db.collection('solicitudes').add(solicitud({ clienteId: OTRO_CLIENTE })),
    );
  });

  test('no se puede crear ya asignada (saltarse el flujo)', async () => {
    const db = como(env, CLIENTE);
    await assertFails(
      db.collection('solicitudes').add(solicitud({ estado: 'asignado' })),
    );
  });

  test('un anónimo no puede crear', async () => {
    await assertFails(comoAnonimo(env).collection('solicitudes').add(solicitud()));
  });

  // `TripRequestFirestoreService.create` (y todas las versiones publicadas):
  // la única clave de negociación que escribe es `contraoferta` vacía.
  test('la solicitud que escribe la app, con contraoferta vacía, se crea', async () => {
    const db = como(env, CLIENTE);
    await assertSucceeds(db.collection('solicitudes').add({
      ...solicitud(),
      estadoContraoferta: 'sin_contraoferta',
      contraoferta: { estado: 'sin_contraoferta', valor: null },
    }));
  });

  // Con una oferta puesta al crear, `aceptarContraoferta` asignaría a un
  // conductor que nunca ofertó, al precio del cliente.
  const oferta = { estado: 'pendiente_cliente', valor: 1, conductor: { id: CONDUCTOR } };
  for (const [clave, valor] of [
    ['contraofertas', { [CONDUCTOR]: oferta }],
    ['contraofertas', {}],
    ['contraoferta', oferta],
    ['contraoferta', { estado: 'sin_contraoferta', valor: 1 }],
    ['conductor', { id: CONDUCTOR }],
    ['conductor', null],
    ['fecha de aceptacion conductor', new Date()],
    ['fechaAceptacionContraoferta', new Date()],
  ]) {
    test(`no se puede crear con ${clave} = ${JSON.stringify(valor)}`, async () => {
      const db = como(env, CLIENTE);
      await assertFails(db.collection('solicitudes').add({ ...solicitud(), [clave]: valor }));
    });
  }
});

describe('solicitudes — leer', () => {
  test('el dueño lee su solicitud', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertSucceeds(como(env, CLIENTE).doc('solicitudes/s1').get());
  });

  test('otro cliente NO puede leerla', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(como(env, OTRO_CLIENTE).doc('solicitudes/s1').get());
  });

  test('un anónimo NO puede leerla', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(comoAnonimo(env).doc('solicitudes/s1').get());
  });

  // PendingSolicitudesController.subscribe — el conductor necesita ver las
  // solicitudes abiertas ANTES de que sean suyas.
  test('un conductor lee una solicitud en buscando que no es suya', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertSucceeds(como(env, CONDUCTOR).doc('solicitudes/s1').get());
  });

  test('un conductor NO lee una solicitud ya asignada a otro', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'asignado', conductorId: OTRO_CONDUCTOR }));
    await assertFails(como(env, CONDUCTOR).doc('solicitudes/s1').get());
  });

  // InicioConductorViewmodel._subscribeAssignedToMe / pantalla de viaje.
  test('el conductor asignado lee su viaje', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'en camino', conductorId: CONDUCTOR }));
    await assertSucceeds(como(env, CONDUCTOR).doc('solicitudes/s1').get());
  });

  // La lista del conductor filtra por estado; la query debe pasar las reglas.
  test('la query de solicitudes en buscando funciona para un conductor', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await sembrar(env, 'solicitudes/s2', solicitud({ clienteId: OTRO_CLIENTE }));
    const db = como(env, CONDUCTOR);
    await assertSucceeds(
      db.collection('solicitudes')
        .where('estado', 'in', ['buscando', 'pending', 'pendiente'])
        .get(),
    );
  });

  test('un cliente NO puede listar todas las solicitudes', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ clienteId: OTRO_CLIENTE }));
    await assertFails(como(env, CLIENTE).collection('solicitudes').get());
  });
});

describe('solicitudes — actualizar', () => {
  // InicioConductorViewmodel.aceptarSolicitud. CONDUCTOR tiene
  // `membresia: 'activa'` sembrada en `sembrarActores` — ver
  // `membresiaVigente()` en firestore.rules.
  test('un conductor con membresía activa acepta una solicitud en buscando', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertSucceeds(
      como(env, CONDUCTOR).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: CONDUCTOR },
      }),
    );
  });

  // DriverRequestFirestoreService.accept: dos conductores tocan "Aceptar" a la
  // vez. Uno gana; al otro se le rechaza y deja de poder leerla.
  test('dos conductores aceptan a la vez: gana uno solo', async () => {
    await sembrar(env, `usuarios/${OTRO_CONDUCTOR}`, { rol: 'conductor', membresia: 'activa' });
    await sembrar(env, 'solicitudes/s1', solicitud());
    const aceptar = (uid) => {
      const db = como(env, uid);
      const ref = db.doc('solicitudes/s1');
      return db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        if (snap.data()?.estado !== 'buscando') throw new Error('no disponible');
        tx.update(ref, { estado: 'asignado', conductor: { id: uid } });
      });
    };
    const uids = [CONDUCTOR, OTRO_CONDUCTOR];
    const resultados = await Promise.allSettled(uids.map(aceptar));
    const ganadores = uids.filter((_, i) => resultados[i].status === 'fulfilled');
    assert.equal(ganadores.length, 1);

    const [ganador] = ganadores;
    const perdedor = uids.find((uid) => uid !== ganador);
    const doc = await assertSucceeds(como(env, ganador).doc('solicitudes/s1').get());
    assert.equal(doc.data().conductor.id, ganador);
    await assertFails(como(env, perdedor).doc('solicitudes/s1').get());
    const abiertas = await assertSucceeds(
      como(env, perdedor).collection('solicitudes')
        .where('estado', 'in', ['buscando', 'pending', 'pendiente']).get(),
    );
    assert.equal(abiertas.size, 0);
  });

  // Auditoría de seguridad (S3): antes esta guarda era 100% del lado del
  // cliente (la transacción de `aceptarSolicitud`); alguien que llamara
  // directo al SDK sin pasar por la app podía tomar viajes sin pagar la
  // membresía. OTRO_CONDUCTOR no tiene `membresia` sembrada.
  test('un conductor SIN membresía activa NO puede autoasignarse', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(
      como(env, OTRO_CONDUCTOR).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: OTRO_CONDUCTOR },
      }),
    );
  });

  // Mismo chequeo, pero por el otro camino que llega a 'asignado':
  // BuscandoTaxiViewModel.aceptarContraofertaDeConductor. El dueño escribe
  // el update, pero el conductor que entra en `conductor.id` es el que debe
  // tener membresía vigente.
  test('el dueño NO puede aceptar la contraoferta de un conductor sin membresía', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(
      como(env, CLIENTE).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: OTRO_CONDUCTOR },
      }),
    );
  });

  // Auditoría de bugs: `membresia` en producción no está garantizada en
  // minúsculas exactas — `membresiaVigente()` usa `.lower()` por eso mismo
  // (mismo motivo que `isAdminRole()`, ver comentario en firestore.rules).
  test('un conductor con membresía "Activa" (mayúscula) también puede asignarse', async () => {
    await sembrar(env, `usuarios/${OTRO_CONDUCTOR}`, {
      rol: 'conductor', membresia: 'Activa',
    });
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertSucceeds(
      como(env, OTRO_CONDUCTOR).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: OTRO_CONDUCTOR },
      }),
    );
  });

  // InicioConductorViewmodel.enviarContraoferta
  test('un conductor envía contraoferta sobre una solicitud en buscando', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertSucceeds(
      como(env, CONDUCTOR).doc('solicitudes/s1').set(
        { contraofertas: { [CONDUCTOR]: { valor: 15000, estado: 'pendiente_cliente' } } },
        { merge: true },
      ),
    );
  });

  // D4 (29/09/2026): un conductor que no es el asignado solo escribe lo que
  // escriben `aceptarSolicitud` y `enviarContraoferta`, nada más.
  describe('conductor no asignado sobre una solicitud en buscando (D4)', () => {
    test('acepta con el payload real de aceptarSolicitud', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud());
      await assertSucceeds(
        como(env, CONDUCTOR).doc('solicitudes/s1').update({
          estado: 'asignado',
          conductor: { id: CONDUCTOR, nombre: 'Conductor' },
          estadoContraoferta: 'sin_contraoferta',
          contraoferta: { estado: 'sin_contraoferta', updatedAt: new Date() },
          'fecha de aceptacion conductor': new Date(),
          updatedAt: new Date(),
        }),
      );
    });

    test('contraoferta con el payload real de enviarContraoferta', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud());
      const oferta = {
        estado: 'pendiente_cliente', valor: 15000,
        conductor: { id: CONDUCTOR }, createdAt: new Date(),
      };
      await assertSucceeds(
        como(env, CONDUCTOR).doc('solicitudes/s1').set({
          estado: 'buscando',
          estadoContraoferta: 'pendiente_cliente',
          updatedAt: new Date(),
          contraoferta: oferta,
          contraofertas: { [CONDUCTOR]: oferta },
        }, { merge: true }),
      );
    });

    test('NO puede cambiar la tarifa', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud());
      await assertFails(
        como(env, CONDUCTOR).doc('solicitudes/s1').update({ tarifa: { total: 1 } }),
      );
    });

    test('NO puede colar otro campo junto con su contraoferta', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud());
      await assertFails(
        como(env, CONDUCTOR).doc('solicitudes/s1').set({
          contraofertas: { [CONDUCTOR]: { valor: 15000 } },
          destino: { direccion: 'otro lado' },
        }, { merge: true }),
      );
    });

    test('NO puede escribir la contraoferta de otro conductor', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud());
      await assertFails(
        como(env, CONDUCTOR).doc('solicitudes/s1').set(
          { contraofertas: { [OTRO_CONDUCTOR]: { valor: 1 } } },
          { merge: true },
        ),
      );
    });

    test('NO puede poner el contraoferta legacy a nombre de otro', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud());
      await assertFails(
        como(env, CONDUCTOR).doc('solicitudes/s1').update({
          contraoferta: { valor: 1, conductor: { id: OTRO_CONDUCTOR } },
        }),
      );
    });

    test('NO puede asignar el viaje a otro conductor', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud());
      await assertFails(
        como(env, CONDUCTOR).doc('solicitudes/s1').update({
          estado: 'asignado',
          conductor: { id: OTRO_CONDUCTOR },
        }),
      );
    });

    test('NO puede cancelar la solicitud de un cliente', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud());
      await assertFails(
        como(env, CONDUCTOR).doc('solicitudes/s1').update({ estado: 'cancelado' }),
      );
    });
  });

  // El bug C3: un conductor NO asignado tocando un viaje ajeno ya en curso.
  test('un conductor ajeno NO puede tocar un viaje en curso de otro', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'en camino', conductorId: OTRO_CONDUCTOR }));
    await assertFails(
      como(env, CONDUCTOR).doc('solicitudes/s1').update({ conductor: { id: CONDUCTOR } }),
    );
  });

  // BuscandoTaxiViewModel.aceptarContraofertaDeConductor / cancelar / actualizar valor
  test('el dueño acepta una contraoferta', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertSucceeds(
      como(env, CLIENTE).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: CONDUCTOR },
      }),
    );
  });

  test('otro cliente NO puede modificarla', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(
      como(env, OTRO_CLIENTE).doc('solicitudes/s1').update({ estado: 'cancelado' }),
    );
  });

  // ViajeConductorViewModel: reportar llegada, comenzar ruta, finalizar, cancelar.
  test('el conductor asignado avanza el estado del viaje', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'asignado', conductorId: CONDUCTOR }));
    const db = como(env, CONDUCTOR);
    await assertSucceeds(db.doc('solicitudes/s1').update({ estado: 'en espera' }));
    await assertSucceeds(db.doc('solicitudes/s1').update({ estado: 'en ruta' }));
    await assertSucceeds(db.doc('solicitudes/s1').update({ estado: 'completado' }));
  });

  // ViajeConductorViewModel.cancelarViaje → SolicitudFirestoreDatasource
  // .marcarCancelada: payload real, también con el pasajero ya a bordo.
  for (const estado of ['asignado', 'en espera', 'en camino', 'en ruta']) {
    test(`el conductor asignado cancela su viaje (${estado})`, async () => {
      await sembrar(env, 'solicitudes/s1', solicitud({ estado, conductorId: CONDUCTOR }));
      await assertSucceeds(
        como(env, CONDUCTOR).doc('solicitudes/s1').set({
          estado: 'cancelado',
          cancelledAt: firebase.firestore.FieldValue.serverTimestamp(),
          updatedAt: firebase.firestore.FieldValue.serverTimestamp(),
          cancelledBy: 'conductor',
          cancelReason: 'El cliente no aparece',
        }, { merge: true }),
      );
    });
  }

  test('otro conductor NO puede cancelar un viaje que no es suyo', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'en ruta', conductorId: OTRO_CONDUCTOR }));
    await assertFails(
      como(env, CONDUCTOR).doc('solicitudes/s1').update({
        estado: 'cancelado',
        cancelledBy: 'conductor',
      }),
    );
  });

  test('un cliente ajeno NO puede cancelar el viaje como conductor', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'en ruta', conductorId: CONDUCTOR }));
    await assertFails(
      como(env, OTRO_CLIENTE).doc('solicitudes/s1').update({
        estado: 'cancelado',
        cancelledBy: 'conductor',
      }),
    );
  });

  describe('valor pactado y penalización', () => {
    const viaje = (estado) =>
      sembrar(env, 'solicitudes/s1', solicitud({ estado, conductorId: CONDUCTOR }));
    const cancelar = (uid, cancelledBy, extra = {}) =>
      como(env, uid).doc('solicitudes/s1').update({
        estado: 'cancelado',
        cancelledBy,
        cancelReason: 'Otro motivo',
        avisoPenalizacion: true,
        ...extra,
      });

    test('con conductor asignado nadie cambia el valor', async () => {
      await viaje('en ruta');
      for (const uid of [CLIENTE, CONDUCTOR]) {
        const ref = como(env, uid).doc('solicitudes/s1');
        await assertFails(ref.update({ 'tarifa.total': 1 }));
        await assertFails(ref.update({ valorServicioPropuesto: 1 }));
        await assertFails(ref.update({ ajustePenalizacion: { valor: 0 } }));
        await assertFails(ref.update({ avisoPenalizacion: true }));
        await assertFails(ref.update({ canceladaEnRuta: true }));
      }
    });

    test('nadie marca a mano que se canceló en ruta', async () => {
      await viaje('en ruta');
      await assertFails(cancelar(CLIENTE, 'cliente', { canceladaEnRuta: true }));
      await assertSucceeds(cancelar(CLIENTE, 'cliente'));
    });

    test('buscando, el cliente sí cambia su oferta, pero no el ajuste', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud());
      const ref = como(env, CLIENTE).doc('solicitudes/s1');
      await assertSucceeds(
        ref.update({ tarifa: { total: 15000 }, valorServicioPropuesto: 15000 }),
      );
      await assertFails(ref.update({ ajustePenalizacion: { valor: 0 } }));
    });

    test('cada uno cancela a su nombre', async () => {
      await viaje('en ruta');
      await assertFails(cancelar(CONDUCTOR, 'cliente'));
      await assertFails(cancelar(CLIENTE, 'conductor'));
      await assertFails(cancelar(CLIENTE, 'cliente', { 'tarifa.total': 1 }));
      await assertSucceeds(cancelar(CLIENTE, 'cliente'));
      await viaje('en ruta');
      await assertSucceeds(cancelar(CONDUCTOR, 'conductor'));
    });

    test('no se crea una solicitud con el ajuste ya puesto', async () => {
      const ref = como(env, CLIENTE).collection('solicitudes');
      await assertFails(ref.add({ ...solicitud(), ajustePenalizacion: { valor: 0 } }));
      await assertFails(ref.add({ ...solicitud(), avisoPenalizacion: true }));
      await assertFails(ref.add({ ...solicitud(), canceladaEnRuta: true }));
      await assertSucceeds(ref.add(solicitud()));
    });

    test('la deuda la lee su dueño o un admin, y nadie la escribe', async () => {
      await sembrar(env, `penalizaciones/${CLIENTE}`, { cliente: { solicitudId: 's0' } });
      const ruta = `penalizaciones/${CLIENTE}`;
      await assertSucceeds(como(env, CLIENTE).doc(ruta).get());
      await assertSucceeds(como(env, ADMIN).doc(ruta).get());
      await assertFails(como(env, CONDUCTOR).doc(ruta).get());
      await assertFails(como(env, CLIENTE).doc(ruta).set({}));
      await assertFails(como(env, CLIENTE).doc(ruta).delete());
    });
  });

  test('un anónimo NO puede modificar nada', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(comoAnonimo(env).doc('solicitudes/s1').update({ estado: 'cancelado' }));
  });

  // Auditoría de seguridad (S5): antes `allow update: if isOwner() || ...`
  // no distinguía estado, así que el pasajero podía bajar `tarifa.total` o
  // reescribir `estado` después de que el viaje ya había terminado.
  describe('viaje ya terminado (estado terminal)', () => {
    test('el dueño NO puede tocar la tarifa de un viaje ya completado', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
      await assertFails(
        como(env, CLIENTE).doc('solicitudes/s1').update({ 'tarifa.total': 0 }),
      );
    });

    test('el dueño NO puede reabrir un viaje cancelado', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'cancelado' }));
      await assertFails(
        como(env, CLIENTE).doc('solicitudes/s1').update({ estado: 'buscando' }),
      );
    });

    // ResumenViajeFirebaseService.guardarCalificacion — sigue escribiendo
    // sobre un doc en 'completado'; es la única excepción a lo de arriba.
    test('el dueño SÍ puede calificar un viaje ya completado', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
      await assertSucceeds(
        como(env, CLIENTE).doc('solicitudes/s1').update({
          calificacion: 5,
          comentarioCalificacion: 'Excelente',
          fechaCalificacion: new Date(),
        }),
      );
    });

    test('calificar no sirve para colar otros campos de contrabando', async () => {
      await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'completado', conductorId: CONDUCTOR }));
      await assertFails(
        como(env, CLIENTE).doc('solicitudes/s1').update({
          calificacion: 5,
          'tarifa.total': 0,
        }),
      );
    });
  });

  test('nadie puede cambiar el dueño (cliente.id) de una solicitud', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(
      como(env, CLIENTE).doc('solicitudes/s1').update({
        cliente: { id: OTRO_CLIENTE, nombre: 'Kevin' },
      }),
    );
  });
});

describe('solicitudes — borrar', () => {
  // Las reglas prohíben borrar a TODOS. El código lo intenta igual
  // (BuscandoTaxiViewModel._borrarSolicitudTrasGracia) y se traga el fallo:
  // este test fija que el borrado del cliente no funciona, para que quede
  // explícito que esos documentos se acumulan.
  test('ni el dueño puede borrar', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(como(env, CLIENTE).doc('solicitudes/s1').delete());
  });

  test('ni un admin puede borrar', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(como(env, ADMIN).doc('solicitudes/s1').delete());
  });
});

describe('solicitudes/{id}/mensajes — chat del viaje', () => {
  beforeEach(async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'en ruta', conductorId: CONDUCTOR }));
  });

  test('el cliente escribe en el chat de su viaje', async () => {
    await assertSucceeds(
      como(env, CLIENTE).collection('solicitudes/s1/mensajes').add({
        senderId: CLIENTE, texto: 'Ya salgo',
      }),
    );
  });

  test('el conductor asignado escribe en el chat', async () => {
    await assertSucceeds(
      como(env, CONDUCTOR).collection('solicitudes/s1/mensajes').add({
        senderId: CONDUCTOR, texto: 'En camino',
      }),
    );
  });

  test('no se puede escribir suplantando a otro', async () => {
    await assertFails(
      como(env, CLIENTE).collection('solicitudes/s1/mensajes').add({
        senderId: CONDUCTOR, texto: 'suplantado',
      }),
    );
  });

  test('un tercero no participa del chat', async () => {
    await assertFails(
      como(env, OTRO_CONDUCTOR).collection('solicitudes/s1/mensajes').get(),
    );
  });

  test('el contenido del mensaje es inmutable y no se puede borrar', async () => {
    await sembrar(env, 'solicitudes/s1/mensajes/m1', { senderId: CLIENTE, texto: 'hola' });
    await assertFails(
      como(env, CLIENTE).doc('solicitudes/s1/mensajes/m1').update({ texto: 'editado' }),
    );
    await assertFails(
      como(env, CONDUCTOR).doc('solicitudes/s1/mensajes/m1').update({ senderId: CONDUCTOR }),
    );
    await assertFails(como(env, CLIENTE).doc('solicitudes/s1/mensajes/m1').delete());
  });

  // `ChatFirestoreDatasource.markMessageRead` hace `update({'readBy.$uid': true})`.
  // Con la regla original (`allow update: if false`) el mensaje se enviaba y se
  // leía bien pero NUNCA se marcaba como leído: el contador de no leídos no
  // bajaba nunca. Detectado en dispositivo real con un permission-denied por
  // cada mensaje abierto.
  describe('acuse de lectura (readBy)', () => {
    beforeEach(async () => {
      await sembrar(env, 'solicitudes/s1/mensajes/m1', {
        senderId: CLIENTE, texto: 'hola', readBy: { [CLIENTE]: true },
      });
    });

    test('el destinatario marca el mensaje como leído', async () => {
      await assertSucceeds(
        como(env, CONDUCTOR).doc('solicitudes/s1/mensajes/m1')
          .update({ [`readBy.${CONDUCTOR}`]: true }),
      );
    });

    test('nadie puede marcar como leído en nombre de otro', async () => {
      await assertFails(
        como(env, CONDUCTOR).doc('solicitudes/s1/mensajes/m1')
          .update({ [`readBy.${CLIENTE}`]: false }),
      );
      await assertFails(
        como(env, CLIENTE).doc('solicitudes/s1/mensajes/m1')
          .update({ [`readBy.${CONDUCTOR}`]: true }),
      );
    });

    test('el acuse no sirve para colar cambios en el mensaje', async () => {
      await assertFails(
        como(env, CONDUCTOR).doc('solicitudes/s1/mensajes/m1').update({
          [`readBy.${CONDUCTOR}`]: true,
          texto: 'editado de contrabando',
        }),
      );
    });

    test('un tercero no puede marcar nada', async () => {
      await assertFails(
        como(env, OTRO_CONDUCTOR).doc('solicitudes/s1/mensajes/m1')
          .update({ [`readBy.${OTRO_CONDUCTOR}`]: true }),
      );
    });

    test('funciona también sobre un mensaje que aún no tiene readBy', async () => {
      await sembrar(env, 'solicitudes/s1/mensajes/m2', {
        senderId: CONDUCTOR, texto: 'sin readBy',
      });
      await assertSucceeds(
        como(env, CLIENTE).doc('solicitudes/s1/mensajes/m2')
          .update({ [`readBy.${CLIENTE}`]: true }),
      );
    });
  });
});

// Un viaje, un conductor: una vez asignada, la solicitud no se reabre ni
// cambia de conductor (carrera cliente-cambia-oferta vs conductor-acepta).
describe('solicitudes — asignación única', () => {
  test('un segundo conductor NO puede tomar una solicitud ya asignada', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'asignado', conductorId: OTRO_CONDUCTOR }));
    await assertFails(
      como(env, CONDUCTOR).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: CONDUCTOR },
      }),
    );
  });

  test('el cliente NO puede reabrir a buscando un viaje ya asignado', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'asignado', conductorId: CONDUCTOR }));
    await assertFails(
      como(env, CLIENTE).doc('solicitudes/s1').set(
        { estado: 'buscando', tarifa: { total: 15000 } },
        { merge: true },
      ),
    );
  });

  test('el cliente NO puede cambiar el conductor de un viaje asignado', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'asignado', conductorId: CONDUCTOR }));
    await assertFails(
      como(env, CLIENTE).doc('solicitudes/s1').update({ conductor: { id: OTRO_CONDUCTOR } }),
    );
  });

  test('el cliente SÍ puede cancelar un viaje asignado', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud({ estado: 'asignado', conductorId: CONDUCTOR }));
    await assertSucceeds(
      como(env, CLIENTE).doc('solicitudes/s1').update({ estado: 'cancelado' }),
    );
  });

  test('el cliente SÍ puede cambiar la oferta mientras sigue buscando', async () => {
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertSucceeds(
      como(env, CLIENTE).doc('solicitudes/s1').set(
        { estado: 'buscando', tarifa: { total: 15000 } },
        { merge: true },
      ),
    );
  });
});

// Pausa por cancelaciones (`sanciones_conductores/{uid}.bloqueadoHasta`, la
// escribe `onSolicitudEstadoChangeConductor`).
describe('solicitudes — pausa por cancelaciones del conductor', () => {
  const enMinutos = (m) => firebase.firestore.Timestamp.fromMillis(Date.now() + m * 60000);

  test('un conductor con pausa vigente NO puede aceptar', async () => {
    await sembrar(env, `sanciones_conductores/${CONDUCTOR}`, { bloqueadoHasta: enMinutos(10) });
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(
      como(env, CONDUCTOR).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: CONDUCTOR },
      }),
    );
  });

  test('el cliente NO puede aceptar la contraoferta de un conductor en pausa', async () => {
    await sembrar(env, `sanciones_conductores/${CONDUCTOR}`, { bloqueadoHasta: enMinutos(10) });
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertFails(
      como(env, CLIENTE).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: CONDUCTOR },
      }),
    );
  });

  test('con la pausa ya vencida vuelve a poder aceptar', async () => {
    await sembrar(env, `sanciones_conductores/${CONDUCTOR}`, {
      bloqueadoHasta: enMinutos(-1),
      cancelaciones: [],
    });
    await sembrar(env, 'solicitudes/s1', solicitud());
    await assertSucceeds(
      como(env, CONDUCTOR).doc('solicitudes/s1').update({
        estado: 'asignado',
        conductor: { id: CONDUCTOR },
      }),
    );
  });

  test('el conductor lee su propia sanción; otro conductor no', async () => {
    await sembrar(env, `sanciones_conductores/${CONDUCTOR}`, { bloqueadoHasta: enMinutos(10) });
    await assertSucceeds(como(env, CONDUCTOR).doc(`sanciones_conductores/${CONDUCTOR}`).get());
    await assertFails(como(env, OTRO_CONDUCTOR).doc(`sanciones_conductores/${CONDUCTOR}`).get());
    await assertSucceeds(como(env, ADMIN).doc(`sanciones_conductores/${CONDUCTOR}`).get());
  });

  test('nadie desde la app puede escribir ni borrar su sanción', async () => {
    await sembrar(env, `sanciones_conductores/${CONDUCTOR}`, { bloqueadoHasta: enMinutos(10) });
    const ref = como(env, CONDUCTOR).doc(`sanciones_conductores/${CONDUCTOR}`);
    await assertFails(ref.set({ bloqueadoHasta: null }));
    await assertFails(ref.delete());
    await assertFails(como(env, ADMIN).doc(`sanciones_conductores/${CONDUCTOR}`).delete());
  });
});

describe('búsqueda: visto por conductores y viajes programados', () => {
  const base = {
    cliente: { id: CLIENTE },
    estado: 'buscando',
    tipoVehiculo: 'carro',
  };

  test('un conductor suma 1 a las vistas de una solicitud abierta', async () => {
    await sembrar(env, 'solicitudes/v1', base);
    await assertSucceeds(
      como(env, CONDUCTOR).doc('solicitudes/v1').update({ vistasConductores: 1 }),
    );
  });

  test('no puede saltarse el conteo ni colar otro campo', async () => {
    await sembrar(env, 'solicitudes/v2', { ...base, vistasConductores: 2 });
    const db = como(env, CONDUCTOR);
    await assertFails(db.doc('solicitudes/v2').update({ vistasConductores: 50 }));
    await assertFails(
      db.doc('solicitudes/v2').update({ vistasConductores: 3, tipoVehiculo: 'moto' }),
    );
  });

  test('el cliente programa un viaje a futuro, no en el pasado', async () => {
    const db = como(env, CLIENTE);
    const nuevo = (fecha) => ({
      cliente: { id: CLIENTE },
      estado: 'programada',
      programadaPara: fecha,
    });
    await assertSucceeds(
      db.doc('solicitudes/p1').set(nuevo(new Date(Date.now() + 3600000))),
    );
    await assertFails(
      db.doc('solicitudes/p2').set(nuevo(new Date(Date.now() - 3600000))),
    );
  });

  test('un conductor no ve un viaje programado', async () => {
    await sembrar(env, 'solicitudes/p3', { ...base, estado: 'programada' });
    await assertFails(como(env, CONDUCTOR).doc('solicitudes/p3').get());
    await assertSucceeds(como(env, CLIENTE).doc('solicitudes/p3').get());
  });

  test('el cliente pide que le avisen y cancela su programado', async () => {
    await sembrar(env, 'solicitudes/a1', base);
    await assertSucceeds(
      como(env, CLIENTE).doc('solicitudes/a1').update({ avisarAlEncontrar: true }),
    );
    await sembrar(env, 'solicitudes/p4', { ...base, estado: 'programada' });
    await assertSucceeds(
      como(env, CLIENTE).doc('solicitudes/p4').update({
        estado: 'cancelado',
        cancelledAt: new Date(),
        cancelledBy: 'cliente',
      }),
    );
  });
});

