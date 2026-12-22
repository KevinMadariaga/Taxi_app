import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/driver_status/driver_status_firestore_service.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../../testing/fakes/functions_error.dart';

void main() {
  final now = DateTime(2026, 12, 21, 10);
  late FakeFirebaseFirestore db;
  late DriverStatusFirestoreService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = DriverStatusFirestoreService(firestore: db);
  });

  test('sin documento: sin validar, \$0 y no puede recibir', () async {
    final status = await service.watch('d1').first;
    expect(status.identity, IdentityState.unverified);
    expect(status.balance, 0);
    expect(status.firstTripPending, isTrue);
    expect(status.activeTrip, isNull);
    expect(status.canReceive(now), isFalse);
  });

  test('lee conductores_estado/{uid} con los nombres del servidor', () async {
    await db.collection('conductores_estado').doc('d1').set({
      'identidad': 'validada',
      'intentosUsados': 1,
      'ultimoRechazo': {
        'tipo': 'fotos',
        'motivo': 'La foto está borrosa',
        'en': Timestamp.fromDate(now),
      },
      'envio': null,
      'autorizacion': {'version': 1, 'en': Timestamp.fromDate(now)},
      'activadoEn': Timestamp.fromDate(now),
      'fotoAprobadaUrl': 'https://foto',
      'deshabilitado': false,
      'pausadoHasta': Timestamp.fromDate(now.add(const Duration(hours: 1))),
      'saldo': 9400,
      'primeraCarreraUsada': 's0',
      'carreraActiva': {
        'id': 's1',
        'valor': 6000,
        'primera': false,
        'asignadaEn': Timestamp.fromDate(now),
        'fallos': 2,
        'revisar': true,
      },
      'porRevisar': true,
    });

    final status = await service.watch('d1').first;
    expect(status.identity, IdentityState.verified);
    expect(status.attemptsUsed, 1);
    expect(status.lastRejection?.byPhotos, isTrue);
    expect(status.lastRejection?.reason, 'La foto está borrosa');
    expect(status.lastRejection?.at, now);
    expect(status.submission, isNull);
    expect(status.consented, isTrue);
    expect(status.approvedPhotoUrl, 'https://foto');
    expect(status.pausedUntil, now.add(const Duration(hours: 1)));
    expect(status.canReceive(now), isFalse);
    expect(status.balance, 9400);
    expect(status.firstTripPending, isFalse);
    expect(status.activeTrip?.id, 's1');
    expect(status.activeTrip?.failures, 2);
    expect(status.activeTrip?.underReview, isTrue);
    expect(status.pendingReview, isTrue);
  });

  test('cada identidad del servidor y una desconocida', () async {
    const values = {
      'sin_validar': IdentityState.unverified,
      'en_revision': IdentityState.inReview,
      'rechazada': IdentityState.rejected,
      'bloqueada': IdentityState.blocked,
      'validada': IdentityState.verified,
      'otra': IdentityState.unverified,
    };
    for (final MapEntry(:key, :value) in values.entries) {
      await db.collection('conductores_estado').doc('d1').set({
        'identidad': key,
      });
      expect((await service.watch('d1').first).identity, value, reason: key);
    }
  });

  test('en revisión: el envío con sus fotos', () async {
    await db.collection('conductores_estado').doc('d1').set({
      'identidad': 'en_revision',
      'envio': {
        'id': 'e1',
        'enviadoEn': Timestamp.fromDate(now),
        'capturas': ['validaciones/d1/e1/1.jpg', 'validaciones/d1/e1/2.jpg'],
        'fotoPerfil': 'https://propuesta',
        'referencia': 'validaciones/d1/e1/referencia.jpg',
      },
    });
    final submission = (await service.watch('d1').first).submission!;
    expect(submission.id, 'e1');
    expect(submission.submittedAt, now);
    expect(submission.capturePaths, hasLength(2));
    expect(submission.proposedPhotoUrl, 'https://propuesta');
    expect(submission.referencePath, 'validaciones/d1/e1/referencia.jpg');
  });

  test('un envío sin id no cuenta como envío', () async {
    await db.collection('conductores_estado').doc('d1').set({
      'identidad': 'en_revision',
      'envio': {'enviadoEn': Timestamp.fromDate(now)},
    });
    expect((await service.watch('d1').first).submission, isNull);
  });

  test(
    'config/comision: entrada en vigor y fin de la membresía, sin pruebas',
    () async {
      final empty = await service.watchProgram().first;
      expect(empty.startsAt, isNull);
      expect(empty.membershipEndedAt, isNull);
      await db.collection('config').doc('comision').set({
        'porcentajeWompi': 0.0265,
        'pruebas': {'d1': Timestamp.fromDate(now)},
        'finMembresia': Timestamp.fromDate(now),
      });
      final program = await service.watchProgram().first;
      expect(program.startsAt, isNull);
      expect(program.membershipEndedAt, now);
      // La lista del grupo de prueba no se lee (D-18): cuenta solo pruebaDesde.
      expect(program.activeFor(DriverStatus.empty, now), isFalse);

      await db.collection('config').doc('comision').set({
        'entradaEnVigor': Timestamp.fromDate(now),
      });
      final started = await service.watchProgram().first;
      expect(started.activeFor(DriverStatus.empty, now), isTrue);
      expect(started.membershipOver(now), isTrue);
    },
  );

  test('pruebaDesde: desde cuándo rige para este conductor (D-18)', () async {
    expect((await service.watch('d1').first).testerSince, isNull);
    await db.collection('conductores_estado').doc('d1').set({
      'pruebaDesde': Timestamp.fromDate(now),
    });
    expect((await service.watch('d1').first).testerSince, now);
  });

  test('terminar membresías llama a terminarMembresias (RF-72)', () async {
    final called = <String>[];
    final withCall = DriverStatusFirestoreService(
      firestore: db,
      call: (name, data) async {
        called.add(name);
        return {'yaTerminada': false, 'finMembresia': 1};
      },
    );
    await withCall.terminateMemberships();
    expect(called, ['terminarMembresias']);
  });

  test('terminar membresías: el rechazo llega en español', () async {
    final withCall = DriverStatusFirestoreService(
      firestore: db,
      call: (_, _) async => throw functionsError(
        'permission-denied',
        message: 'Solo un administrador.',
      ),
    );
    await expectLater(
      withCall.terminateMemberships(),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'Solo un administrador.',
        ),
      ),
    );
  });

  test(
    'cobros por revisar: solo los marcados, para el administrador',
    () async {
      await db.collection('conductores_estado').doc('d1').set({
        'porRevisar': true,
      });
      await db.collection('conductores_estado').doc('d2').set({
        'porRevisar': false,
      });
      await db.collection('conductores_estado').doc('d3').set({'saldo': 0});
      expect(await service.watchPendingReview().first, ['d1']);
    },
  );

  test('activar la comisión llama a activarEntradaEnVigor', () async {
    final called = <String>[];
    final withCall = DriverStatusFirestoreService(
      firestore: db,
      call: (name, data) async {
        called.add(name);
        return {'yaActiva': false};
      },
    );
    await withCall.activateProgram();
    expect(called, ['activarEntradaEnVigor']);
  });

  test('activar la comisión: el rechazo llega en español', () async {
    final withCall = DriverStatusFirestoreService(
      firestore: db,
      call: (_, _) async => throw functionsError(
        'permission-denied',
        message: 'Solo un administrador.',
      ),
    );
    await expectLater(
      withCall.activateProgram(),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'Solo un administrador.',
        ),
      ),
    );
  });
}
