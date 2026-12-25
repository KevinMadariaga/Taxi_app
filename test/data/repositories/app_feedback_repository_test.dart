import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/repositories/app_feedback/app_feedback_repository_firebase.dart';
import 'package:taxi_app/data/services/app_feedback/app_feedback_service.dart';
import 'package:taxi_app/utils/result.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFirebaseFirestore db;
  late AppFeedbackRepositoryFirebase repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    repository = AppFeedbackRepositoryFirebase(
      service: AppFeedbackService(firestore: db),
    );
  });

  test('la opinión se guarda y se da por enviada', () async {
    for (final asDriver in [true, false]) {
      final result = await repository.send(
        userId: 'u1',
        asDriver: asDriver,
        stars: 5,
        message: '',
      );
      expect(result, isA<Ok<void>>());
    }
    final saved = await db.collection('sugerencias').get();
    expect(saved.docs.map((d) => d['tipo']), {'conductor', 'cliente'});
  });

  test('pregunta cada 5 viajes, por separado para cada rol', () async {
    Future<List<int>> asked({required bool asDriver}) async => [
      for (var trip = 1; trip <= 10; trip++)
        if (await repository.takeTurn(asDriver: asDriver)) trip,
    ];
    expect(await asked(asDriver: true), [5, 10]);
    expect(await asked(asDriver: false), [5, 10]);
  });
}
