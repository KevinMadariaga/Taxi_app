import 'package:taxi_app/data/repositories/app_update/app_update_repository.dart';
import 'package:taxi_app/domain/models/app_update.dart';

/// Al volver a la app, ¿hay que avisar de una versión nueva?
class AppUpdateViewModel {
  AppUpdateViewModel({
    required AppUpdateRepository updates,
    DateTime Function()? now,
  }) : _updates = updates,
       _now = now ?? DateTime.now;

  final AppUpdateRepository _updates;
  final DateTime Function() _now;
  DateTime? _lastCheck;

  static const _every = Duration(minutes: 30);

  /// La versión nueva por avisar; `null` si no hay o se revisó hace poco.
  Future<AppUpdate?> onResumed() async {
    final now = _now();
    final last = _lastCheck;
    if (last != null && now.difference(last) < _every) return null;
    _lastCheck = now;
    return _updates.check();
  }

  Future<bool> openStore(AppUpdate update) => _updates.openStore(update);
}
