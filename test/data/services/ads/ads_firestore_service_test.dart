import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/ads/ads_firestore_service.dart';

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
    const text = (title: 'Nuevo', detail: '', whatsapp: '', instagram: '');

    await service.update(ad, text);
    var doc = (await db.collection('anuncios').doc('a1').get()).data()!;
    expect(doc['titulo'], 'Nuevo');
    expect((doc['venceEn'] as Timestamp).toDate(), DateTime(2027));
    expect(doc['imagenUrl'], 'https://x/a.webp');

    await service.update(ad, text, days: 0);
    doc = (await db.collection('anuncios').doc('a1').get()).data()!;
    expect(doc['venceEn'], isNull);
  });
}
