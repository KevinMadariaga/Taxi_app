import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/app_update/app_update_repository.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/domain/models/startup_session.dart';
import 'package:taxi_app/domain/use_cases/resolve_startup_use_case.dart';

/// Arranque: revisa si hay que actualizar y decide con qué pantalla abre.
class SplashViewModel {
  SplashViewModel({
    required AppUpdateRepository updates,
    required ResolveStartupUseCase resolveStartup,
    Duration minimum = AppConstants.splashDuration,
  }) : _updates = updates,
       _resolveStartup = resolveStartup,
       _minimum = minimum;

  final AppUpdateRepository _updates;
  final ResolveStartupUseCase _resolveStartup;
  final Duration _minimum;

  /// Con mala red la consulta a la tienda no responde, y el splash se quedaba
  /// colgado.
  static const _updateTimeout = Duration(seconds: 6);

  Future<AppUpdate?> checkUpdate() =>
      _updates.check().timeout(_updateTimeout, onTimeout: () => null);

  Future<bool> openStore(AppUpdate update) => _updates.openStore(update);

  /// Dura al menos [_minimum], para que se alcance a ver la marca. Si algo
  /// falla, al login.
  Future<StartupSession> resolve() async {
    final minimum = Future<void>.delayed(_minimum);
    StartupSession session;
    try {
      session = await _resolveStartup();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'splash: pantalla inicial');
      session = const StartupSession.signedOut();
    }
    await minimum;
    return session;
  }
}
