import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/user/user_repository_firebase.dart';
import 'package:taxi_app/data/services/user/profile_image_storage_service.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/utils/result.dart';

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
  Future<String> uploadReceipt({
    required String uid,
    required File file,
  }) async => fail ? throw Exception('sin red') : 'comprobante';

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

    test('registrarse como conductor conserva la foto de perfil', () async {
      await repo().registerDriver('u1', vehicle('moto', photo: File('x')));
      final data = await saved();
      expect(data['foto'], 'vieja');
      expect(data['rol'], 'conductor');
      expect(data['solicitudConductor'], isTrue);
      expect(data['solicitudConductorAt'], isNotNull);
      expect(data['servicioActivo'], isFalse);
      expect(data['tipoVehiculo'], 'moto');
    });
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
