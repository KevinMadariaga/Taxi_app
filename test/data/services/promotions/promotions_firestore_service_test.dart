import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/services/promotions/promotions_firestore_service.dart';
import 'package:taxi_app/domain/models/promotion.dart';

void main() {
  test('enviar llama a la función con los campos de siempre', () async {
    Map<String, Object?>? sent;
    final service = PromotionsFirestoreService(
      firestore: FakeFirebaseFirestore(),
      callSend: (data) async => sent = data,
    );
    await service.send(
      title: 'Promo',
      body: 'Texto',
      audience: PromotionAudience.drivers,
      days: 7,
    );
    expect(sent, {
      'titulo': 'Promo',
      'cuerpo': 'Texto',
      'imagenUrl': '',
      'audiencia': 'conductores',
      'diasVigencia': 7,
    });
  });

  test('un mensaje va al público o a los elegidos', () async {
    final sent = <Map<String, Object?>>[];
    final service = PromotionsFirestoreService(
      firestore: FakeFirebaseFirestore(),
      callMessage: (data) async {
        sent.add(data);
        return {'ok': true, 'enviados': data.containsKey('uids') ? 1 : null};
      },
    );
    Future<int?> send(PromotionAudience? audience) => service.sendMessage(
      title: 'Hola',
      body: 'Texto',
      audience: audience,
      userIds: ['a', 'b'],
    );
    expect(await send(null), 1);
    expect(await send(PromotionAudience.clients), isNull);
    expect(sent, [
      {
        'titulo': 'Hola',
        'cuerpo': 'Texto',
        'audiencia': 'usuarios',
        'uids': ['a', 'b'],
      },
      {'titulo': 'Hola', 'cuerpo': 'Texto', 'audiencia': 'clientes'},
    ]);
  });

  test('vistas en el teléfono: misma clave, solo las últimas 30', () async {
    SharedPreferences.setMockInitialValues({
      'promociones_vistas': [for (var i = 0; i < 30; i++) 'p$i'],
    });
    final service = PromotionsFirestoreService(
      firestore: FakeFirebaseFirestore(),
    );
    await service.markSeen('nueva');
    final seen = await service.seenIds();
    expect(seen, hasLength(30));
    expect(seen, contains('nueva'));
    expect(seen, isNot(contains('p0')));
  });

  test('una que ya no existe se lee como null', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('promociones').doc('p1').set({
      'titulo': 'Hola',
      'audiencia': 'clientes',
    });
    final service = PromotionsFirestoreService(firestore: db);
    expect((await service.get('p1'))?.audience, PromotionAudience.clients);
    expect(await service.get('nada'), isNull);
  });
}
