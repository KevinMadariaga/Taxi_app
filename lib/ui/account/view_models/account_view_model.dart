import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/app_info/app_info_repository.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Pestaña "Cuenta" del cliente y del conductor. La comparte "Información del
/// perfil", que así muestra lo recién editado.
class AccountViewModel extends ChangeNotifier {
  AccountViewModel({
    required this.isDriver,
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
    required TripRepository trips,
    required TripRequestRepository requests,
    required AppInfoRepository appInfo,
    required DriverStatusRepository status,
  }) : _auth = auth,
       _users = users,
       _session = session,
       _trips = trips,
       _requests = requests,
       userId = auth.currentUserId {
    load = Command0(_load)..addListener(_notify);
    switchRole = Command0(_switchRole)..addListener(_notify);
    load.execute();
    unawaited(_loadVersion(appInfo));
    final uid = userId;
    // También el cliente: la fila "Validar identidad" (004 RF-9).
    if (uid != null) {
      _statusSub = status.watch(uid).listen((value) {
        _driverStatus = value;
        _onPhaseInputs();
      }, onError: (Object _) {});
      _programSub = status.watchProgram().listen((value) {
        _program = value;
        _onPhaseInputs();
      }, onError: (Object _) {});
    }
  }

  final bool isDriver;
  final String? userId;
  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;
  final TripRepository _trips;
  final TripRequestRepository _requests;

  /// También sirve para refrescar: si falla, queda lo que ya se mostraba.
  late final Command0<void> load;

  /// De cliente a conductor o al revés. Navegar solo si terminó bien: con el
  /// rol viejo en el servidor, el otro inicio saldría vacío.
  late final Command0<void> switchRole;

  AccountProfile? _profile;
  AccountProfile? get profile => _profile;

  /// Viajes completados en este modo; `null` mientras carga o si falla.
  int? _completedTrips;
  int? get completedTrips => _completedTrips;

  String? _version;
  String? get version => _version;

  StreamSubscription<DriverStatus>? _statusSub;
  DriverStatus? _driverStatus;
  StreamSubscription<CommissionProgram>? _programSub;
  CommissionProgram _program = CommissionProgram.none;
  Timer? _phaseTimer;

  /// Con la comisión activa para él (la general o su fecha del grupo de
  /// prueba). Antes no ve "Mis comisiones" ni su aviso (001 RF-70).
  bool get commissionMode =>
      _program.activeFor(_driverStatus ?? DriverStatus.empty, DateTime.now());

  /// Firestore no avisa por el solo paso del tiempo: al llegar la fecha del
  /// grupo de prueba, "Mis comisiones" aparece sin reiniciar. Si el reloj aún no
  /// llega, se vuelve a programar.
  void _onPhaseInputs() {
    _phaseTimer?.cancel();
    final now = DateTime.now();
    final next = _program.nextChange(_driverStatus ?? DriverStatus.empty, now);
    if (next != null) {
      _phaseTimer = Timer(next.difference(now), () {
        if (!_disposed) _onPhaseInputs();
      });
    }
    _notify();
  }

  /// Saldo para comisiones de carreras; `null` mientras carga o si no es
  /// conductor.
  int? get balance => _driverStatus?.balance;

  /// Estado de "Validar identidad"; `null` mientras carga.
  IdentityState? get identity => _driverStatus?.identity;

  /// Para ser conductor primero envía las fotos de su cara. Mientras carga no
  /// se le exige: puede estar ya validado.
  bool get needsIdentityFirst => switch (identity) {
    IdentityState.unverified ||
    IdentityState.rejected ||
    IdentityState.blocked => true,
    _ => false,
  };

  /// Lo que el conductor tiene por hacer en "Datos del conductor"; lo que está
  /// en revisión no cuenta.
  int get pendingDriverSteps => [
    needsIdentityFirst,
    switch (registration) {
      RegistrationState.rejected ||
      RegistrationState.unconfirmed ||
      RegistrationState.none => true,
      _ => false,
    },
    switch (card?.state) {
      CardState.none || CardState.rejected => true,
      _ => false,
    },
  ].where((pending) => pending).length;

  /// "Mis comisiones" (004 RF-19, CA-27): con la comisión activa, identidad
  /// validada y conductor aprobado; la tarjeta no cuenta (respuesta 21).
  bool get walletAvailable {
    final status = _driverStatus;
    return isDriver &&
        commissionMode &&
        status != null &&
        status.identity == IdentityState.verified &&
        status.isActivated;
  }

  /// Fila "Registro de conductor" y su aviso (004 RF-25); `null` mientras
  /// carga.
  RegistrationState? get registration => _driverStatus?.registrationState;

  /// Motivo del rechazo del registro.
  String? get registrationRejection =>
      _driverStatus?.registration?.rejection?.reason;

  /// Fila "Tarjeta de propiedad" del vehículo en uso (004 RF-41): solo para
  /// el conductor aprobado; `null` si no. Sin la marca del servidor, la que
  /// está en revisión o por corregir, o una sin enviar (`CardState.none`).
  VehicleCard? get card {
    final status = _driverStatus;
    if (!isDriver || status == null || !status.isActivated) return null;
    final type = _profile?.driver.isMoto == true ? 'moto' : 'carro';
    if (status.cardInUse) {
      return VehicleCard(type: type, state: CardState.approved);
    }
    final card = status.cards[type];
    return switch (card?.state) {
      CardState.inReview || CardState.rejected => card,
      _ => VehicleCard(type: type),
    };
  }

  /// Su foto aún no la ven los clientes: no está validado con ella (002
  /// RF-27). Validado implica foto aprobada: el servidor quita la validación
  /// al cambiarla.
  bool get photoPending {
    final identity = _driverStatus?.identity;
    return isDriver &&
        identity != null &&
        identity != IdentityState.verified &&
        (_profile?.photoUrl ?? '').isNotEmpty;
  }

  /// Le falta saldo para aceptar (RF-22).
  bool get lowBalance => _driverStatus?.lowBalance ?? false;

  Future<Result<void>> _load() async {
    final uid = userId;
    if (uid == null) return const Result.error(AppException('Sin sesión.'));
    final result = await _users.getAccount(uid);
    switch (result) {
      case Error(:final error):
        return Result.error(error);
      case Ok(:final value):
        _profile = _withAuthFallback(value);
        _notify();
        unawaited(_countTrips(uid));
        if (isDriver) unawaited(_loadRating(uid));
        return const Result.ok(null);
    }
  }

  AccountProfile _withAuthFallback(AccountProfile p) {
    final identity = _auth.currentIdentity;
    return p.copyWith(
      firstName: '${p.firstName}${p.lastName}'.isEmpty
          ? identity?.displayName
          : null,
      email: p.email.isEmpty ? identity?.email : null,
      photoUrl: p.photoUrl.isEmpty ? identity?.photoUrl : null,
    );
  }

  Future<void> _countTrips(String uid) async {
    if (await _trips.countCompleted(uid, asDriver: isDriver) case Ok(
      :final value,
    )) {
      _completedTrips = value;
      _notify();
    }
  }

  /// Conductores calificados antes de que el servidor guardara su promedio.
  Future<void> _loadRating(String uid) async {
    if ((_profile?.driver.ratingCount ?? 0) > 0) return;
    if (await _requests.driverRatingFromTrips(uid) case Ok(:final value)) {
      final p = _profile;
      if (p == null || value.count == 0) return;
      _profile = p.copyWith(
        driver: p.driver.copyWith(
          rating: value.average,
          ratingCount: value.count,
        ),
      );
      _notify();
    }
  }

  Future<void> _loadVersion(AppInfoRepository appInfo) async {
    _version = await appInfo.version();
    _notify();
  }

  Future<Result<void>> _switchRole() async {
    final uid = userId;
    if (uid == null) return const Result.error(AppException('Sin sesión.'));
    final result = isDriver
        ? await _users.switchToClient(uid)
        : await _users.switchToDriver(uid);
    if (result is Ok) {
      await _session.remember(
        role: isDriver ? UserRole.client : UserRole.driver,
      );
    }
    return result;
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _statusSub?.cancel();
    _programSub?.cancel();
    _phaseTimer?.cancel();
    load.removeListener(_notify);
    switchRole.removeListener(_notify);
    super.dispose();
  }
}
