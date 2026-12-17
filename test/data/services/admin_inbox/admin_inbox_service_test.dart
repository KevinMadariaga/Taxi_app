import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/admin_inbox/admin_inbox_service.dart';

void main() {
  test('reporte del cliente sobre su conductor', () {
    final report = AdminInboxService.parseReport('r1', {
      'conductor': 'Luis',
      'motivos': ['Manejo peligroso', 'Grosero'],
      'comentario': 'iba rápido',
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
      'visto': false,
    });
    expect(report.fromDriver, isFalse);
    expect(report.driverName, 'Luis');
    expect(report.reasons, ['Manejo peligroso', 'Grosero']);
    expect(report.comment, 'iba rápido');
    expect(report.seen, isFalse);
  });

  test(
    'reporte viejo de un conductor: motivo en tipo, texto en descripcion',
    () {
      final report = AdminInboxService.parseReport('r2', {
        'rol': 'conductor',
        'tipo': 'Cliente no apareció',
        'descripcion': 'esperé 10 min',
        'visto': true,
      });
      expect(report.fromDriver, isTrue);
      expect(report.driverName, isEmpty);
      expect(report.reasons, ['Cliente no apareció']);
      expect(report.comment, 'esperé 10 min');
      expect(report.seen, isTrue);
    },
  );

  test('marcar visto y contar sin revisar', () async {
    final db = FakeFirebaseFirestore();
    final service = AdminInboxService(firestore: db);
    final doc = await db.collection('sugerencias').add({
      'tipo': 'conductor',
      'mensaje': 'muy buena',
      'estrellas': 5,
      'creadoEn': Timestamp.now(),
      'visto': false,
    });
    expect(await service.watchSuggestions().first, 1);

    await service.markSuggestionSeen(doc.id);

    expect(await service.watchSuggestions().first, 0);
    final list = await service.watchSuggestionList().first;
    expect(list.single.fromDriver, isTrue);
    expect(list.single.stars, 5);
    expect(list.single.seen, isTrue);
  });
}
