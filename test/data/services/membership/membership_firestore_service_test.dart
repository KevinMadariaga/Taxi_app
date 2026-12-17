import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/managed_user/managed_user_firestore_service.dart';
import 'package:taxi_app/data/services/membership/membership_firestore_service.dart';
import 'package:taxi_app/utils/app_exception.dart';

void main() {
  final now = DateTime(2026, 12, 16, 10);
  late FakeFirebaseFirestore db;
  late MembershipFirestoreService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = MembershipFirestoreService(firestore: db);
  });

  Future<Map<String, dynamic>> driver() async =>
      (await db.collection('usuarios').doc('d1').get()).data()!;

  Future<void> activate({bool wasRequested = true}) => service.activate(
    driverId: 'd1',
    driverName: 'Jairo Ortiz',
    days: 30,
    amount: 30000,
    adminId: 'a1',
    wasRequested: wasRequested,
    now: now,
  );

  test(
    'aprobar activa, guarda el pago con su comprobante y lo quita',
    () async {
      await db.collection('usuarios').doc('d1').set({
        'solicitudConductor': true,
        'comprobanteUrl': 'https://c',
        'nombre': 'Jairo',
      });
      await activate();
      final data = await driver();
      expect(data['membresia'], 'activa');
      expect(data['servicioActivo'], isTrue);
      expect(data['solicitudConductor'], isFalse);
      expect(data['nombre'], 'Jairo');
      expect(data.containsKey('comprobanteUrl'), isFalse);
      expect(
        (data['membresiaVence'] as Timestamp).toDate(),
        now.add(const Duration(days: 30)),
      );

      final payment = (await service.watchPaymentsOf('d1').first).single;
      expect(payment.amount, 30000);
      expect(payment.days, 30);
      expect(payment.driverName, 'Jairo Ortiz');
      expect(payment.receiptUrl, 'https://c');
    },
  );

  test('renovar suma a los días que le quedan', () async {
    await db.collection('usuarios').doc('d1').set({
      'membresia': 'activa',
      'membresiaVence': Timestamp.fromDate(now.add(const Duration(days: 4))),
    });
    await activate(wasRequested: false);
    expect(
      ((await driver())['membresiaVence'] as Timestamp).toDate(),
      now.add(const Duration(days: 34)),
    );
  });

  test('si otro administrador ya la aprobó no cobra dos veces', () async {
    await db.collection('usuarios').doc('d1').set({'solicitudConductor': true});
    await activate();
    await expectLater(activate(), throwsA(isA<AppException>()));
    expect(await service.watchPaymentsOf('d1').first, hasLength(1));
  });

  test('quitar como conductor lo saca de la lista de conductores', () async {
    await db.collection('usuarios').doc('d1').set({
      'rol': 'conductor',
      'tipoUsuario': 'conductor',
      'membresia': 'activa',
    });
    final users = ManagedUserFirestoreService(firestore: db);
    expect((await users.watch('d1').first)!.isDriver, isTrue);
    await users.removeDriver('d1');
    final user = (await users.watch('d1').first)!;
    expect(user.isDriver, isFalse);
    expect(user.profile.driver.hasMembershipAt(now), isFalse);
  });

  test(
    'el panel escucha solo conductores; los clientes se leen aparte',
    () async {
      final docs = {
        'd1': {'rol': 'conductor'},
        'd2': {'rol': 'Conductor'},
        'd3': {'tipoUsuario': 'conductor'},
        'd4': {'rol': 'cliente', 'solicitudConductor': true},
        'c1': {'rol': 'cliente', 'nombre': 'Ana'},
        'c2': {'nombre': 'Sin rol'},
      };
      for (final MapEntry(:key, :value) in docs.entries) {
        await db.collection('usuarios').doc(key).set(value);
      }
      final users = ManagedUserFirestoreService(firestore: db);
      final drivers = await users.watchDrivers().first;
      expect(drivers.map((u) => u.id).toSet(), {'d1', 'd2', 'd3', 'd4'});
      final clients = await users.loadClients();
      expect(clients.map((u) => u.id).toSet(), {'c1', 'c2'});
    },
  );
}
