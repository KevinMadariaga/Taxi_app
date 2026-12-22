import 'package:taxi_app/data/repositories/app_update/app_update_repository.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/utils/result.dart';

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
  bool _lastWasMandatory = false;

  static const _every = Duration(minutes: 30);

  /// La versión nueva por avisar; `null` si no hay o se revisó hace poco.
  /// Con una obligatoria pendiente revisa siempre: no se puede saltar. Si la
  /// revisión no respondió (sin red), la próxima vuelta revisa otra vez.
  Future<AppUpdate?> onResumed() async {
    final now = _now();
    final last = _lastCheck;
    if (!_lastWasMandatory && last != null && now.difference(last) < _every) {
      return null;
    }
    final result = await _updates.check();
    final update = switch (result) {
      Ok(:final value) => value,
      Error() => null,
    };
    if (result is Ok) _lastCheck = now;
    _lastWasMandatory = update?.isMandatory ?? false;
    return update;
  }

  Future<bool> openStore(AppUpdate update) => _updates.openStore(update);
}
