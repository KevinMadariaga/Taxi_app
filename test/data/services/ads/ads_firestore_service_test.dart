import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/ads/ads_firestore_service.dart';
import 'package:taxi_app/domain/models/promotion.dart';

void main() {
  test('sin imagen no hay anuncio; los campos se leen en español', () {
    expect(AdsFirestoreService.parse('x', {'titulo': 'a'}), isNull);
    final ad = AdsFirestoreService.parse('a1', {
      'imagenUrl': 'https://x/a.webp',
      'titulo': 'Panadería',
      'whatsapp': '3001234567',
      'venceEn': Timestamp.fromDate(DateTime(2027)),
    })!;
    expect(ad.title, 'Panadería');
    expect(ad.whatsapp, '3001234567');
    expect(ad.place, isNull);
    final located = AdsFirestoreService.parse('a2', {
      'imagenUrl': 'https://x/a.webp',
      'ubicacion': {'lat': 8, 'lng': -73.3, 'direccion': 'Calle 1'},
    })!;
    expect(located.place?.position.latitude, 8);
    expect(located.place?.address, 'Calle 1');
    expect(ad.expiresAt, DateTime(2027));
  });

  test('editar sin días deja el vencimiento; 0 lo quita', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('anuncios').doc('a1').set({
      'imagenUrl': 'https://x/a.webp',
      'creadoEn': Timestamp.fromDate(DateTime(2026)),
      'venceEn': Timestamp.fromDate(DateTime(2027)),
    });
    final service = AdsFirestoreService(firestore: db, currentUid: () => 'adm');
    final ad = (await service.watch().first).single;
    const text = (
      title: 'Nuevo',
      detail: '',
      whatsapp: '',
      instagram: '',
      place: null,
    );

    await service.update(ad, text);
    var doc = (await db.collection('anuncios').doc('a1').get()).data()!;
    expect(doc['titulo'], 'Nuevo');
    expect((doc['venceEn'] as Timestamp).toDate(), DateTime(2027));
    expect(doc['imagenUrl'], 'https://x/a.webp');

    await service.update(ad, text, days: 0);
    doc = (await db.collection('anuncios').doc('a1').get()).data()!;
    expect(doc['venceEn'], isNull);
  });

  test('una prueba se guarda vencida para las versiones instaladas', () async {
    final db = FakeFirebaseFirestore();
    final ref = db.collection('anuncios').doc('a1');
    await ref.set({
      'imagenUrl': 'https://x/a.webp',
      'creadoEn': Timestamp.fromDate(DateTime(2026)),
      'venceEn': Timestamp.fromDate(DateTime(2030)),
    });
    final service = AdsFirestoreService(firestore: db, currentUid: () => 'u1');
    const text = (
      title: '',
      detail: '',
      whatsapp: '',
      instagram: '',
      place: null,
    );

    await service.update(
      (await service.watch().first).single,
      text,
      testers: ['u1'],
    );
    var doc = (await ref.get()).data()!;
    // Lo único que mira la versión instalada.
    expect((doc['venceEn'] as Timestamp).millisecondsSinceEpoch, 0);
    final test_ = (await service.watch().first).single;
    expect(test_.forMe, isTrue);
    expect(test_.expiresAt, DateTime(2030));
    expect(
      AdsFirestoreService.parse('a1', doc, uid: () => 'otro')!.forMe,
      isFalse,
    );

    await service.update(test_, text);
    doc = (await ref.get()).data()!;
    expect((doc['venceEn'] as Timestamp).toDate(), DateTime(2030));
    expect(doc.containsKey('pruebaPara'), isFalse);
    expect(doc.containsKey('venceReal'), isFalse);

    // Solo conductores: los clientes con versión vieja tampoco lo ven.
    await service.update(
      (await service.watch().first).single,
      text,
      audience: PromotionAudience.drivers,
    );
    doc = (await ref.get()).data()!;
    expect((doc['venceEn'] as Timestamp).millisecondsSinceEpoch, 0);
    final forDrivers = (await service.watch().first).single;
    expect(forDrivers.expiresAt, DateTime(2030));
    expect(forDrivers.isFor(PromotionAudience.drivers), isTrue);
    expect(forDrivers.isFor(PromotionAudience.clients), isFalse);
  });
}
