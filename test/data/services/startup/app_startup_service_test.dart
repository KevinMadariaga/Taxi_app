import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/startup/app_startup_service.dart';

void main() {
  test(
    'App Check se activa en release móvil (Android e iOS), no en debug ni web',
    () {
      expect(
        AppStartupService.shouldActivateAppCheck(isDebug: false, isWeb: false),
        isTrue,
      );
      expect(
        AppStartupService.shouldActivateAppCheck(isDebug: true, isWeb: false),
        isFalse,
      );
      expect(
        AppStartupService.shouldActivateAppCheck(isDebug: false, isWeb: true),
        isFalse,
      );
    },
  );

  test('solo se calla el error inofensivo de los mapas', () {
    bool harmless(Object error) => AppStartupService.isHarmlessMapError(error);
    expect(
      harmless(
        PlatformException(
          code: 'channel-error',
          message: 'google_maps_flutter_ios.MapsApi.updateClusterManagers',
        ),
      ),
      isTrue,
    );
    expect(
      harmless(PlatformException(code: 'channel-error', message: 'otro')),
      isFalse,
    );
    expect(harmless(StateError('updateClusterManagers')), isFalse);
  });
}
