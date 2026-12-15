import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/core/services/background_tracking_service.dart';
import 'package:taxi_app/core/services/firebase_service.dart';
import 'package:taxi_app/core/services/tracking_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'driver_tracking_repository.dart';

// ponytail: delega en `TrackingService` (core), que también usan el inicio del
// conductor y el cierre de sesión; se mueve a data/services con ellos.
class DriverTrackingRepositoryLegacy implements DriverTrackingRepository {
  @override
  TripTracking open({required String driverId, required String tripId}) =>
      TripTrackingLegacy(driverId: driverId, tripId: tripId);
}

class TripTrackingLegacy implements TripTracking {
  TripTrackingLegacy({
    required this.driverId,
    required this.tripId,
    TrackingService? tracking,
  }) : _tracking = tracking ?? TrackingService();

  final String driverId;
  final String tripId;
  final TrackingService _tracking;

  /// Arrancar tarda lo que tarde el primer punto del GPS: si en medio piden
  /// parar, hay que apagarlo al terminar de arrancar.
  bool _wanted = false;

  @override
  bool get active => _tracking.isTracking;

  @override
  Future<Result<void>> start() async {
    _wanted = true;
    try {
      await _tracking.iniciarTrackingConEnvio(
        userId: driverId,
        userType: 'conductor',
        solicitudId: tripId,
        distanceFilter: 15.0,
        timeInterval: 10,
        // Es el único envío del viaje: si se cortara en segundo plano, el
        // cliente vería el vehículo quieto.
        allowBackground: true,
      );
      if (!_wanted) await _tracking.detenerTracking();
      return const Result.ok(null);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'driver_tracking: iniciar');
      return const Result.error(
        AppException('Revisa el GPS y los permisos de ubicación.'),
      );
    }
  }

  @override
  Future<void> sendCurrent() async {
    try {
      final position = await _tracking.obtenerUbicacionActual();
      if (position == null) return;
      await _tracking.enviarUbicacion(
        userId: driverId,
        userType: 'conductor',
        position: position,
        solicitudId: tripId,
      );
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'driver_tracking: punto suelto');
    }
  }

  @override
  Future<void> stop() async {
    _wanted = false;
    try {
      await _tracking.detenerTracking();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'driver_tracking: detener');
    }
    // Una versión anterior pudo dejar encendido este otro servicio.
    await stopBackgroundTrackingService();
  }

  @override
  Future<void> sendSimulated(Coordinates position) =>
      FirebaseService().actualizarUbicacionConductorEnSolicitud(
        solicitudId: tripId,
        position: LatLng(position.latitude, position.longitude),
      );
}
