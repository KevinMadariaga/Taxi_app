import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';

void main() {
  test('el token se guarda si el servidor no tiene ese (otro teléfono lo '
      'cambió o lo borró)', () async {
    final user = FakeFirebaseFirestore().doc('usuarios/u1');
    Future<Object?> saved() async => (await user.get()).data()?['fcmToken'];

    expect(await PushService.saveTokenIfNeeded(user, 't1'), isTrue);
    expect(await saved(), 't1');
    expect(await PushService.saveTokenIfNeeded(user, 't1'), isFalse);

    await user.update({'fcmToken': 'otro', 'nombre': 'Ana'});
    expect(await PushService.saveTokenIfNeeded(user, 't1'), isTrue);
    await user.update({'fcmToken': FieldValue.delete()});
    expect(await PushService.saveTokenIfNeeded(user, 't1'), isTrue);
    expect(await saved(), 't1');
    expect((await user.get()).data()?['nombre'], 'Ana');
  });

  test('pedidos a la vez del mismo token escriben una sola vez', () async {
    final running = <String, Future<void>>{};
    var writes = 0;
    Future<void> write() async {
      writes++;
      await Future<void>.delayed(Duration.zero);
    }

    await Future.wait([
      PushService.joinInFlight(running, 'u1|t1', write),
      PushService.joinInFlight(running, 'u1|t1', write),
      PushService.joinInFlight(running, 'u1|t1', write),
    ]);
    expect(writes, 1);

    // Terminado, uno nuevo sí vuelve a correr (si hace falta escribir lo decide el servidor).
    await PushService.joinInFlight(running, 'u1|t1', write);
    expect(writes, 2);
  });

  test('la llegada en vivo se reconoce, y en iPhone no se dibuja', () async {
    expect(await handleLiveArrival({'type': 'otro'}), isFalse);
    expect(
      await handleLiveArrival({
        'type': 'llegada_en_vivo',
        'title': 'Llega en 3 min',
      }, isAndroid: false),
      isTrue,
    );
  });
}
