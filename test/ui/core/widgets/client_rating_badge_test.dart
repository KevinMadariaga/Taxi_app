import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/services/client_rating/client_rating_firestore_service.dart';
import 'package:taxi_app/domain/models/client_rating.dart';
import 'package:taxi_app/ui/core/client_ratings.dart';
import 'package:taxi_app/ui/core/widgets/client_rating_badge.dart';

import '../../../../testing/fakes/fake_client_rating_repository.dart';

void main() {
  testWidgets('promedio y total, o "Nuevo"; cada cliente se lee una vez', (
    tester,
  ) async {
    final repository = FakeClientRatingRepository(const {
      'c1': ClientRating(average: 4.83, count: 12),
    });
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ClientRatings(repository),
        child: const MaterialApp(
          home: Column(
            children: [
              ClientRatingBadge(clientId: 'c1'),
              ClientRatingBadge(clientId: 'c1'),
              ClientRatingBadge(clientId: 'c2'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('4.8'), findsNWidgets(2));
    expect(find.text('(12)'), findsNWidgets(2));
    expect(find.text('Nuevo'), findsOneWidget);
    expect(repository.requested, ['c1', 'c2']);
  });

  testWidgets('sin los promedios a mano no rompe la pantalla', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ClientRatingBadge(clientId: 'c1')),
    );
    expect(tester.takeException(), isNull);
  });

  test('lee el promedio del servidor; sin calificaciones es null', () async {
    final db = FakeFirebaseFirestore();
    final service = ClientRatingFirestoreService(firestore: db);
    expect(await service.get('c1'), isNull);
    await db.doc('calificaciones_clientes/c1').set({
      'promedio': 4.5,
      'total': 2,
    });
    final rating = await service.get('c1');
    expect((rating!.average, rating.count), (4.5, 2));
  });
}
