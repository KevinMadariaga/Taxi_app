import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/models/startup_session.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/use_cases/resolve_startup_use_case.dart';
import 'package:taxi_app/domain/use_cases/restore_session_use_case.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_session_repository.dart';
import '../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../testing/fakes/fake_trip_cache_repository.dart';
import '../../../testing/fakes/fake_trip_repository.dart';
import '../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

class _Restored extends Fake implements RestoreSessionUseCase {
  _Restored(this.session);

  final StartupSession session;

  @override
  Future<StartupSession> call() async => session;
}

const _home = {
  UserRole.client: AuthDestination.clientHome,
  UserRole.driver: AuthDestination.driverHome,
  UserRole.admin: AuthDestination.adminHome,
};

void main() {
  late FakeSessionRepository session;
  late FakeTripRepository trips;
  late FakeTripRequestRepository requests;
  late FakeTripCacheRepository cache;
  late FakeTripAlertsRepository alerts;

  setUp(() {
    session = FakeSessionRepository()..activeTrip = 'v1';
    trips = FakeTripRepository();
    requests = FakeTripRequestRepository();
    cache = FakeTripCacheRepository();
    alerts = FakeTripAlertsRepository();
  });

  Future<StartupSession> open({
    String? userId = 'yo',
    UserRole role = UserRole.client,
    AuthDestination? destination,
  }) {
    final auth = FakeAuthRepository(currentUserId: userId);
    return ResolveStartupUseCase(
      restoreSession: userId == null
          ? RestoreSessionUseCase(
              auth: auth,
              users: FakeUserRepository(),
              session: session,
            )
          : _Restored(
              StartupSession(
                destination: destination ?? _home[role],
                role: role,
              ),
            ),
      auth: auth,
      session: session,
      trips: trips,
      requests: requests,
      cache: cache,
      alerts: alerts,
    )();
  }

  void saved(
    String status, {
    bool? screen,
    bool notify = false,
    String client = 'otro',
    String driver = 'otro',
  }) {
    cache.lastTrip = (tripId: 'v1', asDriver: screen);
    trips.stored['v1'] = Trip(
      id: 'v1',
      status: status,
      notifyWhenFound: notify,
      client: TripParty(id: client),
      driver: TripParty(id: driver),
    );
  }

  test('sin sesión borra los restos y va al login', () async {
    final result = await open(userId: null);
    expect(result.isSignedIn, isFalse);
    expect(session.cleared, isTrue);
  });

  test('sin viaje va a su inicio', () async {
    for (final role in UserRole.values) {
      final result = await open(role: role);
      expect(result.destination, _home[role]);
      expect(result.userId, 'yo');
      expect(result.trip, isNull);
    }
    expect(session.cleared, isFalse);
  });

  test('vuelve al viaje en curso, en la pantalla que tenía', () async {
    for (final status in [
      SolicitudEstado.asignado,
      SolicitudEstado.enEspera,
      SolicitudEstado.enCamino,
      SolicitudEstado.enRuta,
    ]) {
      saved(status, screen: true);
      expect((await open()).trip!.asDriver, isTrue);
      saved(status);
      expect((await open()).trip!.asDriver, isFalse);
      expect((await open(role: UserRole.driver)).trip!.asDriver, isTrue);
    }
  });

  test('el administrador solo vuelve a un viaje suyo', () async {
    saved(SolicitudEstado.enRuta);
    expect((await open(role: UserRole.admin)).trip, isNull);
    saved(SolicitudEstado.enRuta, client: 'yo');
    expect((await open(role: UserRole.admin)).trip!.asDriver, isFalse);
  });

  test('terminado, programado o borrado: lo olvida', () async {
    for (final status in [
      SolicitudEstado.completado,
      SolicitudEstado.cancelado,
      SolicitudEstado.sinRespuesta,
      SolicitudEstado.programada,
    ]) {
      session.activeTrip = 'v1';
      saved(status, screen: false);
      expect((await open()).trip, isNull, reason: status);
      expect(session.activeTrip, isNull, reason: status);
    }
    session.activeTrip = 'v1';
    trips.stored.clear();
    expect((await open()).trip, isNull);
    expect(session.activeTrip, isNull);
    expect(requests.calls, isEmpty);
  });

  test('cerró la app buscando: cancela la búsqueda', () async {
    saved(SolicitudEstado.buscando);
    requests.inactivityResult = const Result.ok(null);
    expect((await open()).trip, isNull);
    expect(requests.calls, ['inactividad']);
    expect(session.activeTrip, isNull);
  });

  test('si un conductor aceptó justo antes, entra al viaje', () async {
    saved(SolicitudEstado.buscando);
    requests.inactivityResult = const Result.ok(SolicitudEstado.asignado);
    expect((await open()).trip!.id, 'v1');
  });

  test('con "Avísame" la búsqueda sigue', () async {
    saved(SolicitudEstado.buscando, notify: true);
    expect((await open()).trip, isNull);
    expect(requests.calls, isEmpty);
  });

  test('sin red vuelve a la pantalla del viaje que tenía abierta', () async {
    trips.fail = true;
    cache.lastTrip = (tripId: 'v1', asDriver: true);
    expect((await open(role: UserRole.driver)).trip!.asDriver, isTrue);
    cache.lastTrip = (tripId: 'v1', asDriver: null);
    expect((await open()).trip, isNull);
  });

  test('conductor sin nada guardado: lo busca en el servidor', () async {
    trips.active = const Trip(id: 'v7', status: SolicitudEstado.enRuta);
    expect((await open(role: UserRole.driver)).trip!.id, 'v7');
    expect(session.activeTrip, 'v7');
    expect((await open()).trip, isNull, reason: 'el cliente no');
  });

  test('sin perfil completo no se abre el viaje', () async {
    saved(SolicitudEstado.enRuta);
    final result = await open(destination: AuthDestination.completeProfile);
    expect(result.trip, isNull);
    expect(result.userId, 'yo');
  });
}
