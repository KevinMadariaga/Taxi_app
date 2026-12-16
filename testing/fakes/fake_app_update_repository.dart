import 'package:taxi_app/data/repositories/app_update/app_update_repository.dart';
import 'package:taxi_app/domain/models/app_update.dart';

class FakeAppUpdateRepository implements AppUpdateRepository {
  AppUpdate? update;
  bool storeOpens = true;
  int checks = 0;
  int storeVisits = 0;

  @override
  Future<AppUpdate?> check() async {
    checks++;
    return update;
  }

  @override
  Future<bool> openStore(AppUpdate update) async {
    storeVisits++;
    return storeOpens;
  }
}
