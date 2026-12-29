import 'dart:async';

import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';

/// [SessionRepository] en memoria.
class FakeSessionRepository implements SessionRepository {
  FakeSessionRepository({this.cached = const CachedSession()});

  /// Lo que devuelve [read] (la caché "del dispositivo").
  CachedSession cached;

  /// Usuarios guardados con [save], en orden.
  final List<AppUser> saved = [];

  @override
  Future<void> save(AppUser user) async => saved.add(user);

  @override
  Future<CachedSession> read() async => cached;

  @override
  Future<void> remember({required UserRole role, bool? profileComplete}) async {
    cached = CachedSession(
      role: role,
      profileComplete: profileComplete ?? cached.profileComplete,
    );
  }

  /// Nombre guardado en el "teléfono".
  String? name;

  final _names = StreamController<String>.broadcast();

  /// Simula que otra pantalla (el perfil) cambió el nombre.
  void emitName(String value) {
    name = value;
    _names.add(value);
  }

  @override
  Future<String?> cachedName() async => name;

  @override
  Stream<String> get cachedNameChanges => _names.stream;

  @override
  Future<void> cacheName(String value) async => name = value;

  /// Usuarios que ya vieron la bienvenida.
  final Set<String> welcomed = {};

  @override
  Future<bool> takeFirstWelcome(String uid) async => welcomed.add(uid);

  /// Usuarios a los que ya se les mostró el globo de medios de pago.
  final paymentsHinted = <String>{};

  @override
  Future<bool> takePaymentsHint(String uid) async => paymentsHinted.add(uid);

  /// Conductores a los que ya se les explicó la ubicación en segundo plano.
  final backgroundNoticed = <String>{};

  @override
  Future<bool> takeBackgroundNotice(String uid) async =>
      backgroundNoticed.add(uid);

  /// Usuarios que ya vieron el globo "Valida tu identidad".
  final identityHinted = <String>{};

  @override
  Future<bool> takeIdentityHint(String uid) async => identityHinted.add(uid);

  /// Toca mostrar el globo de la recogida (se gasta al pedirlo).
  bool pickupHintDue = false;

  @override
  Future<bool> takePickupHint() async {
    final due = pickupHintDue;
    pickupHintDue = false;
    return due;
  }

  bool cleared = false;

  @override
  Future<void> clearLocal() async => cleared = true;

  bool loggedOut = false;

  @override
  Future<void> logout() async => loggedOut = true;

  /// Solicitud activa guardada; `null` si no hay.
  String? activeTrip;

  @override
  Future<bool> hasActiveTrip() async => activeTrip != null;

  @override
  Future<void> rememberActiveTrip(String requestId) async =>
      activeTrip = requestId;

  @override
  Future<void> forgetActiveTrip() async => activeTrip = null;
}
