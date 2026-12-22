import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/managed_user/managed_user_firestore_service.dart';
import 'package:taxi_app/data/services/membership/membership_firestore_service.dart';

void main() {
  final now = DateTime(2026, 12, 16, 10);
  late FakeFirebaseFirestore db;
  late MembershipFirestoreService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = MembershipFirestoreService(firestore: db);
  });

  test('los pagos ya registrados se siguen viendo (RF-45)', () async {
    await db.collection('pagos_membresia').doc('p1').set({
      'conductorId': 'd1',
      'conductorNombre': 'Jairo Ortiz',
      'dias': 30,
      'valor': 30000,
      'comprobanteUrl': 'https://c',
      'creadoEn': Timestamp.fromDate(now),
    });
    await db.collection('pagos_membresia').doc('p2').set({
      'conductorId': 'd2',
      'valor': 10000,
    });
    final payment = (await service.watchPaymentsOf('d1').first).single;
    expect(payment.amount, 30000);
    expect(payment.days, 30);
    expect(payment.receiptUrl, 'https://c');
    expect(payment.paidAt, now);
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
    expect(
      (await db.collection('usuarios').doc('d1').get()).data()!['membresia'],
      '',
    );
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
