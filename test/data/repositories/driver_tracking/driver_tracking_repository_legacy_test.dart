import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:taxi_app/core/services/tracking_service.dart';
import 'package:taxi_app/data/repositories/driver_tracking/driver_tracking_repository_legacy.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../test_helpers/firebase_test_setup.dart';

class _Gps extends Fake implements TrackingService {
  final firstPoint = Completer<bool>();
  Map<String, Object?> options = {};

  @override
  bool isTracking = false;

  @override
  Future<bool> iniciarTrackingConEnvio({
    required String userId,
    required String userType,
    String? solicitudId,
    double distanceFilter = 15.0,
    int timeInterval = 10,
    Function(Position)? onLocationUpdate,
    bool skipPermissionRequest = false,
    bool allowBackground = false,
  }) async {
    options = {
      'userId': userId,
      'userType': userType,
      'solicitudId': solicitudId,
      'allowBackground': allowBackground,
    };
    await firstPoint.future;
    return isTracking = true;
  }

  @override
  Future<void> detenerTracking() async => isTracking = false;
}

void main() {
  setUpAll(setupFirebaseForTests);

  late _Gps gps;
  late TripTrackingLegacy tracking;
  setUp(() {
    gps = _Gps();
    tracking = TripTrackingLegacy(driverId: 'c1', tripId: 'v1', tracking: gps);
  });

  test('envía como conductor, al viaje y también en segundo plano', () async {
    gps.firstPoint.complete(true);
    expect(await tracking.start(), isA<Ok<void>>());
    expect(tracking.active, isTrue);
    expect(gps.options, {
      'userId': 'c1',
      'userType': 'conductor',
      'solicitudId': 'v1',
      'allowBackground': true,
    });
  });

  test('si se cierra el viaje mientras arranca, no queda encendido', () async {
    final starting = tracking.start();
    await tracking.stop();
    gps.firstPoint.complete(true);
    await starting;
    expect(tracking.active, isFalse);
  });

  test('si el GPS falla devuelve un mensaje para mostrar', () async {
    gps.firstPoint.completeError(Exception('permiso denegado'));
    final result = await tracking.start();
    expect('${(result as Error).error}', contains('permisos de ubicación'));
  });
}
