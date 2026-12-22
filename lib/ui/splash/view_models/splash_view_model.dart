import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/app_update/app_update_repository.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/domain/models/startup_session.dart';
import 'package:taxi_app/domain/use_cases/resolve_startup_use_case.dart';
import 'package:taxi_app/utils/result.dart';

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

  /// Red de seguridad para que el splash nunca se quede colgado. La
  /// revisión termina antes: la tienda tiene 4 s y Remote Config 3, a la vez
  /// (spec 001 T22), así que no descarta una obligatoria.
  static const _updateTimeout = Duration(seconds: 6);

  Future<AppUpdate?> checkUpdate() async {
    final result = await _updates.check().timeout(
      _updateTimeout,
      onTimeout: () => const Result.ok(null),
    );
    return switch (result) {
      Ok(:final value) => value,
      Error() => null,
    };
  }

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
