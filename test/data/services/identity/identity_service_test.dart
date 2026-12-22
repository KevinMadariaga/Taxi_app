import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/identity/identity_service.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../../testing/fakes/functions_error.dart';

void main() {
  final now = DateTime(2026, 12, 21, 10);
  late FakeFirebaseFirestore db;
  late List<(String, Map<String, Object?>)> calls;
  late List<String> uploads;

  setUp(() {
    db = FakeFirebaseFirestore();
    calls = [];
    uploads = [];
  });

  IdentityService service({
    Future<Object?> Function(String, Map<String, Object?>)? call,
    Future<void> Function(String, Uint8List)? upload,
    Future<String> Function(String)? downloadUrl,
  }) => IdentityService(
    firestore: db,
    call:
        call ??
        (name, data) async {
          calls.add((name, data));
          return {'ok': true};
        },
    upload:
        upload ??
        (path, bytes) async {
          uploads.add(path);
        },
    downloadUrl: downloadUrl ?? (path) async => 'https://files/$path',
  );

  final photo = Uint8List.fromList([1, 2, 3]);

  Map<String, Object?> inReview(String envioId, DateTime at) => {
    'identidad': 'en_revision',
    'intentosUsados': 1,
    'ultimoRechazo': {
      'tipo': 'fotos',
      'motivo': 'La cara no se ve',
      'en': Timestamp.fromDate(now),
    },
    'fotoAprobadaUrl': 'https://aprobada',
    'envio': {
      'id': envioId,
      'enviadoEn': Timestamp.fromDate(at),
      'capturas': [
        'validaciones/x/$envioId/1.jpg',
        'validaciones/x/$envioId/2.jpg',
        'validaciones/x/$envioId/3.jpg',
      ],
      'referencia': 'validaciones/x/$envioId/referencia.jpg',
      'fotoPerfil': 'https://perfil',
    },
  };

  group('envío del conductor (RF-8, RF-13, RF-14)', () {
    test('autorizar manda la versión del texto', () async {
      await service().consent('v1');
      expect(calls.single.$1, 'identidadAutorizar');
      expect(calls.single.$2, {'version': 'v1'});
    });

    test(
      'sube 1.jpg, 2.jpg y 3.jpg en la carpeta del envío y luego envía',
      () async {
        await service().submit(uid: 'd1', captures: [photo, photo, photo]);
        final envioId = calls.single.$2['envioId'] as String;
        expect(calls.single.$1, 'identidadEnviar');
        expect(RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(envioId), isTrue);
        expect(uploads, [
          'validaciones/d1/$envioId/1.jpg',
          'validaciones/d1/$envioId/2.jpg',
          'validaciones/d1/$envioId/3.jpg',
        ]);
      },
    );

    test(
      'cada envío usa un id nuevo (reintentar no choca con lo subido)',
      () async {
        final s = service();
        await s.submit(uid: 'd1', captures: [photo, photo, photo]);
        await s.submit(uid: 'd1', captures: [photo, photo, photo]);
        expect(calls[0].$2['envioId'], isNot(calls[1].$2['envioId']));
      },
    );

    test('sin 3 capturas no sube ni envía', () async {
      await expectLater(
        service().submit(uid: 'd1', captures: [photo, photo]),
        throwsA(isA<AppException>()),
      );
      expect(uploads, isEmpty);
      expect(calls, isEmpty);
    });

    test('si falla una subida no llama a identidadEnviar', () async {
      final s = service(
        upload: (path, _) async {
          if (path.endsWith('2.jpg')) {
            throw FirebaseException(
              plugin: 'firebase_storage',
              code: 'retry-limit-exceeded',
            );
          }
        },
      );
      await expectLater(
        s.submit(uid: 'd1', captures: [photo, photo, photo]),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('Revisa tu conexión'),
          ),
        ),
      );
      expect(calls, isEmpty);
    });

    test('retirar la autorización', () async {
      await service().withdraw();
      expect(calls.single.$1, 'identidadRetirarAutorizacion');
    });
  });

  group('errores en español', () {
    test('sin red', () async {
      final s = service(
        call: (_, _) async => throw functionsError('unavailable'),
      );
      await expectLater(s.consent('v1'), throwsA(isA<NoConnectionException>()));
    });

    test('el motivo del servidor llega con su mensaje', () async {
      final s = service(
        call: (_, _) async => throw functionsError(
          'failed-precondition',
          message: 'Otro administrador ya resolvió esta revisión.',
          details: {'motivo': 'ya_resuelto'},
        ),
      );
      await expectLater(
        s.approve(driverId: 'd1', submissionId: 'e1'),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            'Otro administrador ya resolvió esta revisión.',
          ),
        ),
      );
    });

    test('un error interno no muestra texto técnico', () async {
      final s = service(
        call: (_, _) async =>
            throw functionsError('internal', message: 'TypeError: x'),
      );
      await expectLater(
        s.withdraw(),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            isNot(contains('TypeError')),
          ),
        ),
      );
    });
  });

  group('administrador (RF-15, RF-16, RF-17, RF-19, RF-23)', () {
    test('pendientes de la más antigua a la más reciente', () async {
      final estados = db.collection('conductores_estado');
      await estados.doc('nuevo').set(inReview('e3', now));
      await estados
          .doc('viejo')
          .set(inReview('e1', now.subtract(const Duration(days: 2))));
      await estados
          .doc('medio')
          .set(inReview('e2', now.subtract(const Duration(hours: 3))));
      await estados.doc('validado').set({'identidad': 'validada'});

      final list = await service().watchPending().first;
      expect(list.map((r) => r.driverId), ['viejo', 'medio', 'nuevo']);
    });

    test('lee envío, intentos, último rechazo y foto aprobada', () async {
      await db
          .collection('conductores_estado')
          .doc('d1')
          .set(inReview('e1', now));
      final r = (await service().watchPending().first).single;
      expect(r.submission.id, 'e1');
      expect(r.submission.submittedAt, now);
      expect(r.submission.capturePaths, hasLength(3));
      expect(r.submission.proposedPhotoUrl, 'https://perfil');
      expect(r.submission.referencePath, 'validaciones/x/e1/referencia.jpg');
      expect(r.status.approvedPhotoUrl, 'https://aprobada');
      expect(r.status.attemptsUsed, 1);
      expect(r.status.attemptsLeft, 2);
      expect(r.status.lastRejection!.byPhotos, isTrue);
      expect(r.status.lastRejection!.reason, 'La cara no se ve');
    });

    test('enlaces de las capturas para mostrarlas', () async {
      await db
          .collection('conductores_estado')
          .doc('d1')
          .set(inReview('e1', now));
      final r = (await service().watchPending().first).single;
      final urls = await service().photoUrls(r);
      expect(urls.captures, [
        'https://files/validaciones/x/e1/1.jpg',
        'https://files/validaciones/x/e1/2.jpg',
        'https://files/validaciones/x/e1/3.jpg',
      ]);
      // La copia que hizo el servidor: la foto del perfil puede ya no estar.
      expect(urls.proposed, 'https://files/validaciones/x/e1/referencia.jpg');
    });

    test('si referencia.jpg no se puede leer, las capturas sí', () async {
      await db
          .collection('conductores_estado')
          .doc('d1')
          .set(inReview('e1', now));
      final r = (await service().watchPending().first).single;
      final urls = await service(
        downloadUrl: (path) async => path.endsWith('referencia.jpg')
            ? throw Exception('object-not-found')
            : 'https://files/$path',
      ).photoUrls(r);
      expect(urls.captures, hasLength(3));
      expect(urls.proposed, isNull);
    });

    test('envío sin referencia: solo las capturas', () async {
      final data = inReview('e1', now);
      (data['envio'] as Map).remove('referencia');
      await db.collection('conductores_estado').doc('d1').set(data);
      final paths = <String>[];
      final r = (await service().watchPending().first).single;
      expect(r.submission.referencePath, isNull);
      final urls = await service(
        downloadUrl: (path) async {
          paths.add(path);
          return 'https://files/$path';
        },
      ).photoUrls(r);
      expect(urls.proposed, isNull);
      expect(paths, hasLength(3));
    });

    test('decisiones anteriores, de la más reciente a la más vieja', () async {
      final decisiones = db
          .collection('conductores_estado')
          .doc('d1')
          .collection('decisiones');
      await decisiones.add({
        'envioId': 'e1',
        'decision': 'rechazar',
        'tipo': 'fotos',
        'motivo': 'Borrosa',
        'por': 'a1',
        'en': Timestamp.fromDate(now.subtract(const Duration(days: 1))),
      });
      await decisiones.add({
        'envioId': null,
        'decision': 'desbloquear',
        'tipo': null,
        'motivo': null,
        'por': 'a2',
        'en': Timestamp.fromDate(now),
      });
      await decisiones.add({
        'envioId': 'e0',
        'decision': 'rechazar',
        'tipo': 'datos',
        'motivo': 'Placa',
        'por': 'a1',
        'en': Timestamp.fromDate(now.subtract(const Duration(days: 2))),
      });

      final list = await service().watchDecisions('d1').first;
      expect(list.map((d) => d.type), [
        IdentityDecisionType.unlocked,
        IdentityDecisionType.rejectedPhotos,
        IdentityDecisionType.rejectedData,
      ]);
      expect(list[1].reason, 'Borrosa');
      expect(list[0].at, now);
    });

    test(
      'aprobar, rechazar y desbloquear mandan lo que espera el servidor',
      () async {
        final s = service();
        await s.approve(driverId: 'd1', submissionId: 'e1');
        await s.reject(
          driverId: 'd1',
          submissionId: 'e1',
          byPhotos: false,
          reason: ' La placa no coincide ',
        );
        await s.unlock('d1');
        expect(calls.map((c) => c.$1), [
          'identidadDecidir',
          'identidadDecidir',
          'identidadDesbloquear',
        ]);
        expect(calls[0].$2, {
          'conductorId': 'd1',
          'envioId': 'e1',
          'decision': 'aprobar',
        });
        expect(calls[1].$2, {
          'conductorId': 'd1',
          'envioId': 'e1',
          'decision': 'rechazar',
          'tipo': 'datos',
          'motivo': 'La placa no coincide',
        });
        expect(calls[2].$2, {'conductorId': 'd1'});
      },
    );

    test('rechazar sin motivo no llama al servidor', () async {
      await expectLater(
        service().reject(
          driverId: 'd1',
          submissionId: 'e1',
          byPhotos: true,
          reason: '  ',
        ),
        throwsA(isA<AppException>()),
      );
      expect(calls, isEmpty);
    });
  });
}
