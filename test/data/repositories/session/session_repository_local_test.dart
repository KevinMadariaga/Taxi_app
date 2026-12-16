import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/repositories/session/session_repository_local.dart';
import 'package:taxi_app/data/services/session/session_cache_service.dart';

import '../../../test_helpers/firebase_test_setup.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  test('el globo de la recogida sale una vez al día', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = SessionRepositoryLocal(cache: SessionCacheService());
    expect(await repo.takePickupHint(), isTrue);
    expect(await repo.takePickupHint(), isFalse);

    final yesterday = DateTime.now().subtract(const Duration(hours: 25));
    await (await SharedPreferences.getInstance()).setInt(
      'aviso_recogida_visto_en',
      yesterday.millisecondsSinceEpoch,
    );
    expect(await repo.takePickupHint(), isTrue);
  });
}
