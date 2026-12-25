import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';

void main() {
  test('findLive cuenta solo las ofertas que esperan al cliente', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('solicitudes').add({
      'estado': 'buscando',
      'cliente': {'id': 'c1', 'nombre': 'Ana', 'foto': 'https://foto'},
      'tarifa': {'total': 7000},
      'contraofertas': {
        'd1': {'estado': 'pendiente_cliente', 'valor': 8000},
        'd2': {'estado': 'rechazada', 'valor': 9000},
      },
    });
    await db.collection('solicitudes').add({'estado': 'completado'});
    final live = await TripFirestoreService(firestore: db).findLive();
    expect(live.single.offerCount, 1);
    expect(live.single.isSearching, isTrue);
    expect(live.single.trip.fare, 7000);
    expect(live.single.trip.client.photoUrl, 'https://foto');
  });
}
