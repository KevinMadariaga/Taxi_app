import 'package:flutter/widgets.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';

/// Servicio de ubicación en segundo plano de versiones anteriores.
///
/// Ya no se enciende: en iOS no enviaba nada y el cliente veía al conductor
/// quieto con la pantalla apagada. Ahora el GPS del viaje sigue en el mismo
/// stream (`DriverTrackingService`). Esto solo queda para apagarlo si alguien
/// actualizó la app con un viaje andando.
class BackgroundTrackingService {
  Future<void> configure() => FlutterBackgroundService().configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onBackgroundServiceStart,
      autoStart: false,
      isForegroundMode: true,
      notificationChannelId: 'tracking_channel',
      initialNotificationTitle: 'Ride',
      initialNotificationContent: '',
    ),
    iosConfiguration: IosConfiguration(
      autoStart: false,
      onForeground: onBackgroundServiceStart,
      onBackground: onIosBackground,
    ),
  );

  Future<void> stop() async {
    try {
      final service = FlutterBackgroundService();
      if (await service.isRunning()) service.invoke('stop');
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'BackgroundTrackingService: detener');
    }
  }
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async => true;

@pragma('vm:entry-point')
void onBackgroundServiceStart(ServiceInstance service) {
  WidgetsFlutterBinding.ensureInitialized();
  service.on('stop').listen((_) => service.stopSelf());
  // Nadie lo enciende a propósito: si arrancó, lo revivió el sistema.
  service.stopSelf();
}
