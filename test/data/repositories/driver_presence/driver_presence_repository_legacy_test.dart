import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/datos/conductores_presentes_repository_impl.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository_legacy.dart';
import 'package:taxi_app/data/services/driver_presence/driver_presence_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

void main() {
  test('sin posición solo da señal de vida: no pisa la publicada', () async {
    final db = FakeFirebaseFirestore();
    final repo = DriverPresenceRepositoryLegacy(
      legacy: ConductoresPresentesRepositoryImpl(firestore: db),
      service: DriverPresenceFirestoreService(firestore: db),
    );
    await repo.publish(
      'c1',
      vehicleType: 'moto',
      position: const Coordinates(8, -73),
    );
    await repo.publish('c1', vehicleType: 'moto');

    final data = (await db.collection('conductores_conectados').doc('c1').get())
        .data()!;
    expect(data['ubicacion'], {'lat': 8, 'lng': -73});
    expect(data['tipoVehiculo'], 'moto');
    expect(data['updatedAt'], isNotNull);

    expect((await repo.watch().first).single.id, 'c1');
    await repo.remove('c1');
    expect(await repo.watch().first, isEmpty);
  });
}
