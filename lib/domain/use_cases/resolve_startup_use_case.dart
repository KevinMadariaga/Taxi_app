import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_cache/trip_cache_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/models/resumed_trip.dart';
import 'package:taxi_app/domain/models/startup_session.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/use_cases/restore_session_use_case.dart';
import 'package:taxi_app/utils/result.dart';

/// Con qué abre la app: el login, la pantalla que le falta al usuario, su
/// viaje en curso o su inicio.
class ResolveStartupUseCase {
  ResolveStartupUseCase({
    required RestoreSessionUseCase restoreSession,
    required AuthRepository auth,
    required SessionRepository session,
    required TripRepository trips,
    required TripRequestRepository requests,
    required TripCacheRepository cache,
    required TripAlertsRepository alerts,
  }) : _restoreSession = restoreSession,
       _auth = auth,
       _session = session,
       _trips = trips,
       _requests = requests,
       _cache = cache,
       _alerts = alerts;

  final RestoreSessionUseCase _restoreSession;
  final AuthRepository _auth;
  final SessionRepository _session;
  final TripRepository _trips;
  final TripRequestRepository _requests;
  final TripCacheRepository _cache;
  final TripAlertsRepository _alerts;

  /// Sin red, la cancelación no responde: no se deja a nadie en el splash.
  static const _cancelTimeout = Duration(seconds: 8);

  Future<StartupSession> call() async {
    final session = await _restoreSession();
    final userId = _auth.currentUserId;
    if (!session.isSignedIn || userId == null) {
      // Restos de una sesión anterior: si no, se restauraría un viaje ajeno.
      await _session.clearLocal();
      return const StartupSession.signedOut();
    }
    final atHome = switch (session.destination!) {
      AuthDestination.clientHome ||
      AuthDestination.driverHome ||
      AuthDestination.adminHome => true,
      AuthDestination.completeProfile ||
      AuthDestination.accountDisabled => false,
    };
    return StartupSession(
      destination: session.destination,
      role: session.role,
      user: session.user,
      userId: userId,
      trip: atHome
          ? await _resumeTrip(userId, session.role ?? UserRole.client)
          : null,
    );
  }

  Future<ResumedTrip?> _resumeTrip(String userId, UserRole role) async {
    final last = await _cache.last(asDriver: role == UserRole.driver);
    if (last.tripId case final tripId?) {
      switch (await _trips.find(tripId)) {
        case Ok(value: final trip?):
          final resumed = await _resume(trip, userId, role, last.asDriver);
          if (resumed != null) return resumed;
        case Ok():
          await _session.forgetActiveTrip();
        case Error():
          // No se pudo verificar: mejor su pantalla de viaje, que se corrige
          // sola, que dejarlo sin contexto.
          if (last.asDriver case final asDriver?) {
            return ResumedTrip(tripId, asDriver: asDriver);
          }
      }
    }
    // El cliente sin viaje guardado ve los que siguen andando en su inicio.
    if (role == UserRole.client) return null;

    final found = await _trips.findActive(
      userId,
      asDriver: role == UserRole.driver,
    );
    if (found case Ok(value: final trip?)) {
      await _session.rememberActiveTrip(trip.id);
      return _resume(trip, userId, role, null);
    }
    return null;
  }

  /// [lastAsDriver]: qué pantalla del viaje tenía abierta; `null` si ninguna.
  Future<ResumedTrip?> _resume(
    Trip trip,
    String userId,
    UserRole role,
    bool? lastAsDriver,
  ) async {
    if (!await _isOngoing(trip)) {
      await _session.forgetActiveTrip();
      return null;
    }
    if (lastAsDriver != null) {
      return ResumedTrip(trip.id, asDriver: lastAsDriver);
    }
    if (role == UserRole.driver || trip.driver.id == userId) {
      return ResumedTrip(trip.id, asDriver: true);
    }
    if (role == UserRole.client || trip.client.id == userId) {
      await _alerts.tripOngoing();
      return ResumedTrip(trip.id, asDriver: false);
    }
    return null;
  }

  Future<bool> _isOngoing(Trip trip) async {
    if (trip.status != SolicitudEstado.buscando) {
      return SolicitudEstado.isSesionActiva(trip.status);
    }
    // Se fue a propósito con "Avísame": sigue buscando y lo muestra el inicio.
    if (trip.notifyWhenFound) return false;
    // La app se cerró buscando: se cancela, salvo que un conductor acabe de
    // aceptar.
    final cancelled = await _requests
        .cancelForInactivity(trip.id)
        .timeout(_cancelTimeout, onTimeout: () => const Result.ok(null));
    return switch (cancelled) {
      Ok(value: final status?) => SolicitudEstado.isSesionActiva(status),
      _ => false,
    };
  }
}
