import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/vehicle_card/vehicle_card_service.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../../testing/fakes/functions_error.dart';

void main() {
  late List<String> steps;
  late List<Map<String, Object?>> sent;

  setUp(() {
    steps = [];
    sent = [];
  });

  VehicleCardService service({
    Future<Object?> Function(String, Map<String, Object?>)? call,
    Future<void> Function(String, Uint8List)? upload,
  }) => VehicleCardService(
    call:
        call ??
        (name, data) async {
          steps.add(name);
          sent.add(data);
          return {'ok': true};
        },
    upload:
        upload ??
        (path, _) async {
          steps.add(path);
        },
  );

  final photos = CardPhotos(
    front: Uint8List.fromList([1]),
    back: Uint8List.fromList([2]),
  );
  const vehicle = VehicleChanges(
    type: 'moto',
    plate: ' abc12d ',
    model: ' Pulsar ',
    color: 'Negra',
  );

  test(
    'sube frente y reverso en tarjetas/{uid}/{envioId}/ y solo después envía',
    () async {
      await service().submit(uid: 'd1', type: 'carro', photos: photos);
      final envioId = sent.single['envioId'] as String;
      expect(RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(envioId), isTrue);
      expect(steps, [
        'tarjetas/d1/$envioId/frente.jpg',
        'tarjetas/d1/$envioId/reverso.jpg',
        'tarjetaEnviar',
      ]);
      // Tarjeta suelta (RF-41): sin vehículo ni registro.
      expect(sent.single, {
        'envioId': envioId,
        'tipo': 'carro',
        'registro': false,
        'enUso': false,
      });
    },
  );

  test('"Ser conductor": el vehículo con la foto ya subida', () async {
    await service().submit(
      uid: 'd1',
      type: 'moto',
      photos: photos,
      vehicle: vehicle,
      photoUrl: 'https://foto',
      registration: true,
    );
    expect(sent.single['registro'], isTrue);
    expect(sent.single['vehiculo'], {
      'placa': 'ABC12D',
      'modelo': 'Pulsar',
      'color': 'Negra',
      'foto': 'https://foto',
    });
  });

  test(
    'reutilizar la tarjeta suelta: sin subir fotos, con su envioId',
    () async {
      await service().submit(
        uid: 'd1',
        type: 'moto',
        reuseId: 'c1',
        vehicle: vehicle,
        photoUrl: 'https://foto',
        registration: true,
      );
      expect(steps, ['tarjetaEnviar']);
      expect(sent.single['envioId'], 'c1');
    },
  );

  test('sin fotos ni tarjeta para reutilizar: no sube ni llama', () async {
    await expectLater(
      service().submit(uid: 'd1', type: 'moto'),
      throwsA(isA<AppException>()),
    );
    expect(steps, isEmpty);
  });

  test('una foto de 5 MB o más: no sube ni llama', () async {
    final big = CardPhotos(
      front: Uint8List(5 * 1024 * 1024),
      back: Uint8List.fromList([2]),
    );
    await expectLater(
      service().submit(uid: 'd1', type: 'moto', photos: big),
      throwsA(isA<AppException>()),
    );
    expect(steps, isEmpty);
  });

  test('si falla una subida no llama a tarjetaEnviar', () async {
    final s = service(
      upload: (path, _) async {
        steps.add(path);
        if (path.endsWith('reverso.jpg')) {
          throw FirebaseException(
            plugin: 'firebase_storage',
            code: 'retry-limit-exceeded',
          );
        }
      },
    );
    await expectLater(
      s.submit(uid: 'd1', type: 'moto', photos: photos),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          contains('Revisa tu conexión'),
        ),
      ),
    );
    expect(steps.where((s) => s == 'tarjetaEnviar'), isEmpty);
  });

  test('sin red: error de conexión', () async {
    final s = service(
      call: (_, _) async => throw functionsError('unavailable'),
    );
    await expectLater(
      s.submit(uid: 'd1', type: 'moto', photos: photos),
      throwsA(isA<NoConnectionException>()),
    );
  });

  test('otra en revisión: el mensaje del servidor', () async {
    final s = service(
      call: (_, _) async => throw functionsError(
        'failed-precondition',
        message: 'Ya hay una tarjeta en revisión para este vehículo.',
        details: {'motivo': 'tarjeta_en_revision'},
      ),
    );
    await expectLater(
      s.submit(uid: 'd1', type: 'moto', photos: photos),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'Ya hay una tarjeta en revisión para este vehículo.',
        ),
      ),
    );
  });

  test('la suelta cambió (respuesta 25): CardChangedException', () async {
    final s = service(
      call: (_, _) async => throw functionsError(
        'failed-precondition',
        message: 'Tu tarjeta de propiedad cambió. Toma las fotos de nuevo.',
        details: {'motivo': 'tarjeta_cambiada'},
      ),
    );
    await expectLater(
      s.submit(
        uid: 'd1',
        type: 'moto',
        reuseId: 'c1',
        vehicle: vehicle,
        photoUrl: 'https://foto',
        registration: true,
      ),
      throwsA(isA<CardChangedException>()),
    );
  });

  group('reintento con las mismas fotos (mismo envioId)', () {
    test('no vuelve a subir el lado que ya subió y usa el mismo id', () async {
      var failBack = true;
      final s = service(
        upload: (path, _) async {
          steps.add(path);
          if (failBack && path.endsWith('reverso.jpg')) {
            failBack = false;
            throw FirebaseException(plugin: 'firebase_storage', code: 'x');
          }
        },
      );
      await expectLater(
        s.submit(uid: 'd1', type: 'moto', photos: photos),
        throwsA(isA<AppException>()),
      );
      final id = steps.first.split('/')[2];
      steps.clear();
      await s.submit(uid: 'd1', type: 'moto', photos: photos);
      expect(steps, ['tarjetas/d1/$id/reverso.jpg', 'tarjetaEnviar']);
      expect(sent.single['envioId'], id);
    });

    test(
      'el lado intentado que ya existe (permiso denegado): sigue con la llamada',
      () async {
        var attempts = 0;
        final s = service(
          upload: (path, _) async {
            steps.add(path);
            if (path.endsWith('reverso.jpg')) {
              attempts++;
              // 1.º: subió pero no llegó la respuesta; 2.º: ya existe.
              throw FirebaseException(
                plugin: 'firebase_storage',
                code: attempts == 1 ? 'retry-limit-exceeded' : 'unauthorized',
              );
            }
          },
        );
        await expectLater(
          s.submit(uid: 'd1', type: 'moto', photos: photos),
          throwsA(isA<AppException>()),
        );
        final id = steps.first.split('/')[2];
        await s.submit(uid: 'd1', type: 'moto', photos: photos);
        expect(sent.single['envioId'], id);
      },
    );

    test('sin red dos veces en el mismo lado: no sigue sin esa foto y la '
        'vuelve a subir', () async {
      var failures = 2;
      final s = service(
        upload: (path, _) async {
          steps.add(path);
          if (failures > 0) {
            failures--;
            throw FirebaseException(
              plugin: 'firebase_storage',
              code: 'retry-limit-exceeded',
            );
          }
        },
      );
      for (var i = 0; i < 2; i++) {
        await expectLater(
          s.submit(uid: 'd1', type: 'moto', photos: photos),
          throwsA(
            isA<AppException>().having(
              (e) => e,
              'conserva las fotos',
              isNot(isA<CardPhotosRejectedException>()),
            ),
          ),
        );
      }
      expect(sent, isEmpty);
      steps.clear();
      await s.submit(uid: 'd1', type: 'moto', photos: photos);
      expect(steps.first, endsWith('frente.jpg'));
      expect(steps, hasLength(3));
    });

    test('si falló la llamada, el reintento no sube nada', () async {
      var fail = true;
      final s = service(
        call: (name, data) async {
          steps.add(name);
          if (fail) {
            fail = false;
            throw functionsError('unavailable');
          }
          sent.add(data);
          return null;
        },
      );
      await expectLater(
        s.submit(uid: 'd1', type: 'moto', photos: photos),
        throwsA(isA<NoConnectionException>()),
      );
      final id = steps.first.split('/')[2];
      steps.clear();
      await s.submit(uid: 'd1', type: 'moto', photos: photos);
      expect(steps, ['tarjetaEnviar']);
      expect(sent.single['envioId'], id);
    });

    test('fotos nuevas, otro tipo u otra placa: envioId nuevo', () async {
      var fail = true;
      final s = service(
        call: (name, data) async {
          sent.add(data);
          if (fail) throw functionsError('unavailable');
          return null;
        },
      );
      Future<void> attempt(String type, CardPhotos p, String plate) => s
          .submit(
            uid: 'd1',
            type: type,
            photos: p,
            vehicle: VehicleChanges(
              type: type,
              plate: plate,
              model: 'Pulsar',
              color: 'Negra',
            ),
            photoUrl: 'https://foto',
          )
          .catchError((_) {});
      await attempt('moto', photos, 'ABC12D');
      await attempt('moto', photos, ' abc12d ');
      expect(sent[1]['envioId'], sent[0]['envioId']);
      await attempt('moto', photos, 'XYZ98E');
      await attempt('carro', photos, 'XYZ98E');
      await attempt(
        'carro',
        CardPhotos(front: photos.front, back: photos.back),
        'XYZ98E',
      );
      final ids = {for (final d in sent.skip(1)) d['envioId']};
      expect(ids, hasLength(4));
      fail = false;
      await attempt('carro', photos, 'XYZ98E');
      expect(sent.last['envioId'], sent[3]['envioId']);
      // Salió bien: otro envío con esas fotos ya es otro.
      await attempt('carro', photos, 'XYZ98E');
      expect(sent.last['envioId'], isNot(sent[3]['envioId']));
    });
  });
}
