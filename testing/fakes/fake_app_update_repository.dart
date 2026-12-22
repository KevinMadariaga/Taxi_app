import 'package:taxi_app/data/repositories/app_update/app_update_repository.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/utils/result.dart';

class FakeAppUpdateRepository implements AppUpdateRepository {
  AppUpdate? update;

  /// La revisión no respondió (sin red o la tienda no contestó).
  bool fails = false;
  bool storeOpens = true;
  int checks = 0;
  int storeVisits = 0;

  @override
  Future<Result<AppUpdate?>> check() async {
    checks++;
    return fails ? Result.error(Exception('sin red')) : Result.ok(update);
  }

  @override
  Future<bool> openStore(AppUpdate update) async {
    storeVisits++;
    return storeOpens;
  }
}
