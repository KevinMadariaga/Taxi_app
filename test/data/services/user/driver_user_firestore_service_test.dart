import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserFirestoreService service;
  DocumentReference<Map<String, dynamic>> ref() =>
      db.collection('usuarios').doc('c1');

  setUp(() {
    db = FakeFirebaseFirestore();
    service = UserFirestoreService(firestore: db);
  });

  test('watchDriver espera al perfil: el token FCM solo no cuenta', () async {
    await ref().set({'fcmToken': 't'});
    final first = service.watchDriver('c1').first;
    await Future<void>.delayed(Duration.zero);
    await ref().set({
      'rol': 'conductor',
      'nombre': 'Ana',
      'apellido': 'Ruiz',
      'placa': 'ABC123',
      'foto': 'f1',
      'fotoUrl': 'f2',
      'tipoVehiculo': 'Moto',
      'modeloVehiculo': 'Honda CB 125',
      'disponible': true,
      'membresia': 'activa',
      'calificacionPromedio': 4.5,
      'totalCalificaciones': 10,
    });
    final driver = await first;
    expect(driver.name, 'Ana Ruiz');
    expect(driver.plate, 'ABC123');
    expect(driver.photoUrl, 'f1');
    expect(driver.isMoto, isTrue);
    expect(driver.vehicleModel, 'Honda CB 125');
    expect(driver.isConnected, isTrue);
    expect(driver.hasMembershipAt(DateTime.now()), isTrue);
    expect(driver.rating, 4.5);
    expect(driver.ratingCount, 10);
  });

  test('membresía: activa, vencida y sin plazo', () {
    final now = DateTime(2026, 12, 15);
    DriverProfile until(DateTime? end) => DriverProfile(
      id: 'c1',
      membershipActive: true,
      membershipExpiresAt: end,
    );
    expect(until(null).hasMembershipAt(now), isTrue);
    expect(
      until(now.add(const Duration(days: 1))).hasMembershipAt(now),
      isTrue,
    );
    expect(until(now).hasMembershipAt(now), isFalse);
    expect(const DriverProfile(id: 'c1').hasMembershipAt(now), isFalse);
  });

  test(
    'conectar, vencer y volver a cliente escriben las claves de siempre',
    () async {
      await ref().set({'nombre': 'Ana', 'solicitudConductor': true});
      await service.setDriverAvailable('c1', true);
      var data = (await ref().get()).data()!;
      expect(data['disponible'], isTrue);
      expect(data['rol'], 'conductor');
      expect(data['tipoUsuario'], 'conductor');
      expect(data['nombre'], 'Ana');

      await service.expireMembership('c1');
      data = (await ref().get()).data()!;
      expect(data['membresia'], '');
      expect(data['servicioActivo'], isFalse);

      await service.switchToClient('c1');
      data = (await ref().get()).data()!;
      expect(data['rol'], 'cliente');
      expect(data['solicitudConductor'], isTrue);
    },
  );
}
