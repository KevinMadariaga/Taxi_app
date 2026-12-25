import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/managed_user/managed_user_firestore_service.dart';
import 'package:taxi_app/data/services/membership/membership_firestore_service.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../../testing/fakes/functions_error.dart';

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

  test(
    'quitar conductor va por la función quitarConductor (004 RF-35)',
    () async {
      await db.collection('usuarios').doc('d1').set({
        'rol': 'conductor',
        'tipoUsuario': 'conductor',
        'membresia': 'activa',
      });
      final calls = <(String, Map<String, Object?>)>[];
      final users = ManagedUserFirestoreService(
        firestore: db,
        call: (name, data) async {
          calls.add((name, data));
          return {'ok': true};
        },
      );
      await users.removeDriver('d1');
      expect(calls.single.$1, 'quitarConductor');
      expect(calls.single.$2, <String, Object?>{'uid': 'd1'});
      // El perfil lo escribe el servidor, no la app.
      expect(
        (await db.collection('usuarios').doc('d1').get()).data()!['rol'],
        'conductor',
      );
    },
  );

  test('si quitarConductor falla, no escribe nada y lo dice', () async {
    await db.collection('usuarios').doc('d1').set({'rol': 'conductor'});
    final users = ManagedUserFirestoreService(
      firestore: db,
      call: (_, _) async => throw functionsError('unavailable'),
    );
    await expectLater(
      users.removeDriver('d1'),
      throwsA(isA<NoConnectionException>()),
    );
    expect((await db.collection('usuarios').doc('d1').get()).data(), {
      'rol': 'conductor',
    });
  });

  test('quitar una cuenta que ya no existe: mensaje claro', () async {
    final users = ManagedUserFirestoreService(
      firestore: db,
      call: (_, _) async =>
          throw functionsError('not-found', message: 'La cuenta no existe.'),
    );
    await expectLater(
      users.removeDriver('x'),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'La cuenta ya no existe.',
        ),
      ),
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
