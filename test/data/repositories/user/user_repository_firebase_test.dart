import 'dart:io';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/user/user_repository_firebase.dart';
import 'package:taxi_app/data/services/user/profile_image_storage_service.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';
import 'package:taxi_app/data/services/vehicle_card/vehicle_card_service.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/functions_error.dart';

class _Images implements ProfileImageStorageService {
  bool fail = false;
  final deleted = <String>[];

  @override
  Future<String> upload({required String uid, required File file}) async =>
      'nueva';

  @override
  Future<String> uploadReady({
    required String uid,
    required File file,
    required String kind,
  }) async => fail ? throw Exception('sin red') : 'nueva_$kind';

  @override
  Future<void> deleteByUrl(String url) async => deleted.add(url);
}

class _FailingUsers extends UserFirestoreService {
  _FailingUsers({super.firestore});

  @override
  Future<void> updateProfile(
    String uid,
    ProfileChanges changes, {
    String? photoUrl,
  }) async => throw Exception('sin red');

  @override
  Future<void> saveVehicle(
    String uid,
    VehicleChanges vehicle, {
    required String photoUrl,
    required bool inUse,
  }) async => throw Exception('sin red');
}

void main() {
  late FakeFirebaseFirestore db;
  late _Images images;
  final changes = ProfileChanges(
    firstName: 'Laura ',
    lastName: 'Gómez',
    phone: '3000000000',
    photo: File('foto.webp'),
  );
  Future<Map<String, dynamic>> saved() async =>
      (await db.collection('usuarios').doc('u1').get()).data()!;

  setUp(() async {
    db = FakeFirebaseFirestore();
    images = _Images();
    await db.collection('usuarios').doc('u1').set({
      'nombre': 'Ana',
      'rol': 'conductor',
      'foto': 'vieja',
      'fotoVehiculo': 'carro_viejo',
      'placa': 'ABC123',
      'vehiculos': {
        'carro': {'placa': 'ABC123', 'foto': 'carro_viejo'},
        'moto': {'placa': 'MOT12A'},
      },
    });
  });

  test(
    'guarda sin tocar el vehículo y solo entonces borra la foto vieja',
    () async {
      final repo = UserRepositoryFirebase(
        users: UserFirestoreService(firestore: db),
        images: images,
      );
      expect(await repo.updateProfile('u1', changes), isA<Ok<void>>());

      final data = await saved();
      expect(data['nombre'], 'Laura');
      expect(data['foto'], 'nueva_profile');
      expect(data['placa'], 'ABC123');
      expect(data['fotoVehiculo'], 'carro_viejo');
      expect(data['rol'], 'conductor');
      expect(data['vehiculos']['carro'], {
        'placa': 'ABC123',
        'foto': 'carro_viejo',
      });
      expect(data['vehiculos']['moto'], {'placa': 'MOT12A'});
      expect(images.deleted, ['vieja']);
    },
  );

  test('si falla la subida o el guardado, la foto vieja sigue', () async {
    images.fail = true;
    final upload = UserRepositoryFirebase(
      users: UserFirestoreService(firestore: db),
      images: images,
    );
    expect(await upload.updateProfile('u1', changes), isA<Error<void>>());

    images.fail = false;
    final write = UserRepositoryFirebase(
      users: _FailingUsers(firestore: db),
      images: images,
    );
    expect(await write.updateProfile('u1', changes), isA<Error<void>>());

    expect((await saved())['foto'], 'vieja');
    expect(images.deleted, isEmpty);
  });

  test('datos de cobro: solo cambia los pagos del perfil', () async {
    final before = await saved();
    final repo = UserRepositoryFirebase(
      users: UserFirestoreService(firestore: db),
      images: images,
    );
    final result = await repo.savePaymentAccounts(
      'u1',
      const PaymentAccounts(nequi: ' 3001112233', bank: 'Nu', account: '9'),
    );
    expect(result, isA<Ok<void>>());
    expect(await saved(), {
      ...before,
      'pagos': {'nequi': '3001112233', 'banco': 'Nu', 'cuenta': '9'},
    });
  });

  test('getAccount completa con el perfil viejo del conductor', () async {
    await db.collection('usuarios').doc('u2').set({'placa': 'NUEVA1'});
    await db.collection('conductores').doc('u2').set({
      'nombre': 'Luis',
      'placa': 'VIEJA1',
      'email': 'luis@example.com',
    });
    final account = await UserFirestoreService(firestore: db).getAccount('u2');
    expect(account.displayName, 'Luis');
    expect(account.driver.plate, 'NUEVA1');
    expect(account.email, 'luis@example.com');
    expect(account.vehicles.single.plate, 'NUEVA1');
  });

  group('vehículos', () {
    VehicleChanges vehicle(String type, {File? photo, String url = ''}) =>
        VehicleChanges(
          type: type,
          plate: 'xyz987',
          model: 'Spark',
          color: 'Rojo',
          photo: photo,
          photoUrl: url,
        );
    UserRepositoryFirebase repo([UserFirestoreService? users]) =>
        UserRepositoryFirebase(
          users: users ?? UserFirestoreService(firestore: db),
          images: images,
          syncPromos: () async {},
        );

    test('el que está en uso cambia también lo que ve el pasajero', () async {
      final result = await repo().saveVehicle(
        'u1',
        vehicle('carro', photo: File('x'), url: 'carro_viejo'),
        inUse: true,
      );
      expect((result as Ok<String>).value, 'nueva_vehicle');
      await pumpEventQueue();
      final data = await saved();
      expect(data['placa'], 'XYZ987');
      expect(data['tipoVehiculo'], 'carro');
      expect(data['fotoVehiculo'], 'nueva_vehicle');
      expect(data['vehiculos']['moto'], {'placa': 'MOT12A'});
      expect(images.deleted, ['carro_viejo']);
    });

    test('guardar el otro no toca el que está en uso', () async {
      await repo().saveVehicle('u1', vehicle('moto', url: 'm'), inUse: false);
      final data = await saved();
      expect(data['placa'], 'ABC123');
      expect(data['vehiculos']['moto']['placa'], 'XYZ987');
    });

    test('si falla el guardado, la foto anterior sigue', () async {
      final result = await repo(_FailingUsers(firestore: db)).saveVehicle(
        'u1',
        vehicle('carro', photo: File('x'), url: 'carro_viejo'),
        inUse: true,
      );
      await pumpEventQueue();
      expect(result, isA<Error<String>>());
      expect(images.deleted, isEmpty);
    });

    test('no borra una foto que usa el otro vehículo', () async {
      await repo().saveVehicle(
        'u1',
        vehicle('moto', photo: File('x'), url: 'carro_viejo'),
        inUse: false,
      );
      await pumpEventQueue();
      expect(images.deleted, isEmpty);
    });
  });

  group('con tarjeta de propiedad (004 D-23, D-24)', () {
    late List<String> steps;
    late List<Map<String, Object?>> sent;
    final card = CardPhotos(
      front: Uint8List.fromList([1]),
      back: Uint8List.fromList([2]),
    );
    VehicleChanges vehicle(String type, {File? photo, String url = ''}) =>
        VehicleChanges(
          type: type,
          plate: 'xyz987',
          model: 'Spark',
          color: 'Rojo',
          photo: photo,
          photoUrl: url,
        );
    UserRepositoryFirebase repo() => UserRepositoryFirebase(
      users: UserFirestoreService(firestore: db),
      images: images,
      syncPromos: () async {},
      cards: VehicleCardService(
        call: (name, data) async {
          steps.add(name);
          sent.add(data);
          return {'ok': true};
        },
        upload: (path, _) async => steps.add(path),
      ),
    );

    setUp(() {
      steps = [];
      sent = [];
    });

    test(
      '"Ser conductor" va por la función: la app no escribe el perfil',
      () async {
        final result = await repo().registerDriver(
          'u1',
          vehicle('moto', photo: File('x')),
          card: card,
        );
        expect(result, isA<Ok<void>>());
        expect(steps.last, 'tarjetaEnviar');
        expect(steps.where((s) => s.startsWith('tarjetas/u1/')), hasLength(2));
        expect(sent.single['registro'], isTrue);
        expect(sent.single['tipo'], 'moto');
        expect((sent.single['vehiculo'] as Map)['foto'], 'nueva_vehicle');
        final data = await saved();
        expect(data['foto'], 'vieja');
        expect(data['solicitudConductor'], isNull);
        expect(data['tipoVehiculo'], isNull);
      },
    );

    test('reenvío con la tarjeta suelta: sin subir fotos', () async {
      final result = await repo().registerDriver(
        'u1',
        vehicle('moto', url: 'moto_foto'),
        cardSubmissionId: 'c1',
      );
      expect(result, isA<Ok<void>>());
      expect(steps, ['tarjetaEnviar']);
      expect(sent.single['envioId'], 'c1');
      expect((sent.single['vehiculo'] as Map)['foto'], 'moto_foto');
    });

    test('"Ser conductor" sin tarjeta: error y no llama', () async {
      final result = await repo().registerDriver(
        'u1',
        vehicle('moto', url: 'm'),
      );
      expect(result, isA<Error<void>>());
      expect(steps, isEmpty);
    });

    test('vehículo con placa nueva va por la función (RF-40)', () async {
      final result = await repo().saveVehicle(
        'u1',
        vehicle('carro', url: 'carro_viejo'),
        inUse: true,
        card: card,
      );
      expect((result as Ok<String>).value, 'carro_viejo');
      expect(sent.single['registro'], isFalse);
      expect(sent.single['enUso'], isTrue);
      expect((sent.single['vehiculo'] as Map)['placa'], 'XYZ987');
      expect((await saved())['placa'], 'ABC123');
    });

    test('sin cambio de placa escribe como hoy, sin la función', () async {
      await repo().saveVehicle('u1', vehicle('moto', url: 'm'), inUse: false);
      expect(steps, isEmpty);
      expect((await saved())['vehiculos']['moto']['placa'], 'XYZ987');
    });

    test('tarjeta suelta del vehículo que ya tiene (RF-41)', () async {
      expect(await repo().submitCard('u1', 'carro', card), isA<Ok<void>>());
      expect(sent.single['tipo'], 'carro');
      expect(sent.single.containsKey('vehiculo'), isFalse);
    });

    test(
      'la suelta cambió: CardChangedException para pedir las fotos',
      () async {
        final failing = UserRepositoryFirebase(
          users: UserFirestoreService(firestore: db),
          images: images,
          syncPromos: () async {},
          cards: VehicleCardService(
            call: (_, _) async => throw functionsError(
              'failed-precondition',
              details: {'motivo': 'tarjeta_cambiada'},
            ),
            upload: (_, _) async {},
          ),
        );
        final result = await failing.registerDriver(
          'u1',
          vehicle('moto', url: 'm'),
          cardSubmissionId: 'c1',
        );
        expect((result as Error<void>).error, isA<CardChangedException>());
      },
    );
  });

  test('deleteProfile borra el perfil', () async {
    final repo = UserRepositoryFirebase(
      users: UserFirestoreService(firestore: db),
      images: images,
    );
    expect(await repo.deleteProfile('u1'), isA<Ok<void>>());
    expect((await db.collection('usuarios').doc('u1').get()).exists, isFalse);
  });
}
