import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/repositories/session/session_repository_local.dart';
import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/driver_presence/driver_presence_firestore_service.dart';
import 'package:taxi_app/data/services/location/background_tracking_service.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/data/services/session/session_cache_service.dart';

import '../../../../testing/fakes/fake_user_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

/// Anota si la cuenta seguía abierta al desvincular: sin sesión, las reglas
/// rechazan borrar el token.
class _Push extends Fake implements PushService {
  _Push(this.auth);
  final FirebaseAuthService auth;
  String? unlinkedFor;
  int refreshes = 0;

  @override
  Future<void> unlink() async {
    unlinkedFor = auth.currentUserId;
    throw Exception('sin red');
  }

  @override
  Future<void> refreshToken() async => refreshes++;
}

class _OldTracking extends Fake implements BackgroundTrackingService {
  @override
  Future<void> stop() async {}
}

class _Notifications extends Fake implements LocalNotificationsService {
  bool cleared = false;

  @override
  Future<void> cancelAll() async => cleared = true;
}

void main() {
  setUpAll(setupFirebaseForTests);

  late FirebaseAuthService auth;
  late _Push push;
  late _Notifications notifications;
  late FakeFirebaseFirestore db;

  SessionRepositoryLocal build() => SessionRepositoryLocal(
    cache: SessionCacheService(),
    auth: auth,
    presence: DriverPresenceFirestoreService(firestore: db),
    oldTracking: _OldTracking(),
    push: push,
    notifications: notifications,
  );

  setUp(() {
    auth = FirebaseAuthService(
      auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'u1')),
    );
    push = _Push(auth);
    notifications = _Notifications();
    db = FakeFirebaseFirestore();
  });

  test('cerrar sesión limpia todo aunque un paso falle', () async {
    SharedPreferences.setMockInitialValues({
      // De este teléfono, no de la cuenta: se queda.
      'bienvenida_vista_u1': true,
      'cached_user_name': 'Ana',
      'conductor_solicitud_activa': 'v0',
      'solicitud_progreso_v0': true,
      'route_cache_v0': '{}',
      'trip_cache_route_v0': '{}',
      'active_solicitud_screen': 'viaje_conductor',
    });
    await db.doc('conductores_conectados/u1').set({'tipoVehiculo': 'moto'});
    final repo = build();
    await repo.save(fakeAppUser());
    await repo.rememberActiveTrip('v1');
    expect(await repo.hasActiveTrip(), isTrue);
    expect(push.refreshes, 1);
    final prefs = await SharedPreferences.getInstance();
    // Las leen el arranque y el vigilante nativo de cierre de la app.
    expect(prefs.getBool('is_logged_in'), isTrue);
    expect(prefs.getString('user_uid'), isNotEmpty);
    expect(prefs.getString('active_solicitud_id'), 'v1');

    await repo.logout();
    expect(push.unlinkedFor, 'u1');
    expect(auth.currentUserId, isNull);
    expect(notifications.cleared, isTrue);
    expect((await db.doc('conductores_conectados/u1').get()).exists, isFalse);
    expect(prefs.getKeys(), {'bienvenida_vista_u1'});
    expect(await repo.hasActiveTrip(), isFalse);
  });

  test('el globo de la recogida sale una vez al día', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = build();
    expect(await repo.takePickupHint(), isTrue);
    expect(await repo.takePickupHint(), isFalse);

    final yesterday = DateTime.now().subtract(const Duration(hours: 25));
    await (await SharedPreferences.getInstance()).setInt(
      'aviso_recogida_visto_en',
      yesterday.millisecondsSinceEpoch,
    );
    expect(await repo.takePickupHint(), isTrue);
  });
}
