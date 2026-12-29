import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/membership/membership_repository.dart';
import 'package:taxi_app/data/repositories/report/report_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/phone.dart';
import 'package:taxi_app/utils/result.dart';

enum DriverAction { removeDriver, disable, enable }

/// Todo lo de un conductor en un solo lugar: datos, saldo y comisión, pagos
/// del modo anterior (RF-45) y las acciones del administrador.
class AdminDriverViewModel extends ChangeNotifier {
  AdminDriverViewModel({
    required this.driverId,
    required AuthRepository auth,
    required ManagedUserRepository users,
    required DriverPauseRepository pauses,
    required MembershipRepository memberships,
    required DriverStatusRepository status,
    required IdentityRepository identity,
    required WalletRepository wallet,
    required TripRepository trips,
    required ReportRepository reports,
    required ExternalAppsRepository externalApps,
    DateTime Function()? now,
  }) : _reports = reports,
       _externalApps = externalApps,
       _now = now ?? DateTime.now {
    final adminId = auth.currentUserId ?? '';
    act = Command1(
      (action) => switch (action) {
        DriverAction.removeDriver => users.removeDriver(driverId),
        DriverAction.disable => users.setDisabled(
          driverId,
          true,
          adminId: adminId,
        ),
        DriverAction.enable => users.setDisabled(
          driverId,
          false,
          adminId: adminId,
        ),
      },
    )..addListener(notifyListeners);
    pauseFor = Command1(
      (duration) =>
          pauses.pauseUntil(driverId, _now().add(duration), adminId: adminId),
    )..addListener(notifyListeners);
    adjust = Command0(() async {
      final amount = _adjustAmount;
      if (!canApplyAdjust || amount == null) {
        return const Result.error(AppException('Falta el valor o el motivo.'));
      }
      final result = await wallet.adjust(
        driverId: driverId,
        amount: _subtract ? -amount : amount,
        reason: _adjustReason.trim(),
        adjustmentId: _adjustmentId ??= _newAdjustmentId(),
        resolveReview: _resolving,
      );
      if (result is Ok) _resetAdjust();
      return result;
    })..addListener(notifyListeners);

    _listen(users.watch(driverId), _onDriver);
    _listen(status.watch(driverId), (value) {
      _status = value;
      _statusLoaded = true;
    });
    _listen(
      identity.watchDecisions(driverId),
      (value) => _identityApprovedAt = value
          .where((d) => d.isIdentity && d.type == IdentityDecisionType.approved)
          .firstOrNull
          ?.at,
    );
    _listen(status.watchProgram(), (value) => _program = value);
    _listen(wallet.watchMovements(driverId), (value) => _movements = value);
    _listen(wallet.watchRecharges(driverId), (value) => _recharges = value);
    _listen(pauses.watch(driverId), (pause) => _pause = pause);
    _listen(
      memberships.watchPaymentsOf(driverId),
      (payments) => _payments = payments,
    );
    unawaited(_countTrips(trips));
  }

  final String driverId;
  final ReportRepository _reports;
  final ExternalAppsRepository _externalApps;
  final DateTime Function() _now;
  DateTime get now => _now();

  late final Command1<void, DriverAction> act;

  /// [Duration.zero] quita la pausa.
  late final Command1<void, Duration> pauseFor;

  bool get isBusy => act.running || pauseFor.running || adjust.running;

  // ── Validación ────────────────────────────────────────────────────────

  bool _statusLoaded = false;

  /// Los tres pasos aprobados.
  bool get isValidated => _statusLoaded && _status.missingStep == null;

  DateTime? _identityApprovedAt;

  /// Si ese paso está aprobado y cuándo, si quedó anotado.
  ({bool done, DateTime? at}) stepOf(ValidationStep step) => switch (step) {
    ValidationStep.identity => (
      done: _status.identity == IdentityState.verified,
      at: _identityApprovedAt,
    ),
    ValidationStep.registration => (
      done: _status.isActivated,
      at: _status.activatedAt,
    ),
    ValidationStep.card => (
      done: _status.cardInUse,
      at: _status.cards[_driver?.profile.driver.vehicleType]?.decidedAt,
    ),
  };

  // ── Saldo y comisión (spec 001 RF-32, RF-33) ──────────────────────────

  DriverStatus _status = DriverStatus.empty;
  DriverStatus get status => _status;
  CommissionProgram _program = CommissionProgram.none;

  /// La comisión ya rige para él (entrada en vigor o grupo de prueba).
  bool get commissionActive => _program.activeFor(_status, now);

  List<WalletMovement> _movements = const [];
  List<WalletMovement> get movements => _movements;
  List<Recharge> _recharges = const [];
  List<Recharge> get recharges => _recharges;

  /// Nivel "puede recibir" de RF-2; quien decide es el servidor.
  bool get canReceive => _status.canReceive(now, requiresCard: requiresCard);

  /// `config/comision.exigirTarjeta`.
  bool get requiresCard => _program.requiresCard;

  /// Puede aceptar una carrera normal: la primera no pide saldo; después,
  /// al menos $2.000 (si la comisión de la carrera es mayor, el servidor pide
  /// esa al aceptar).
  bool get canAccept => canReceive && !_status.lowBalance;

  late final Command0<bool> adjust;
  String _adjustText = '';
  String _adjustReason = '';
  bool _subtract = false;
  bool _resolveReview = false;

  /// El mismo mientras no cambie el formulario: si el servidor aplicó el ajuste
  /// pero se perdió la respuesta, reintentar no lo repite.
  String? _adjustmentId;

  static String _newAdjustmentId() =>
      '${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(1 << 32)}';

  int? get _adjustAmount =>
      int.tryParse(_adjustText.replaceAll(RegExp('[^0-9]'), ''));

  bool get _resolving => _resolveReview && _status.pendingReview;

  bool get subtract => _subtract;
  bool get resolveReview => _resolveReview;
  String get adjustReason => _adjustReason;

  /// Valor mayor que $0 y motivo (RF-33, CA-22). $0 solo al resolver la
  /// revisión: la cierra sin cobrar.
  bool get canApplyAdjust {
    final amount = _adjustAmount;
    return amount != null &&
        (amount > 0 || _resolving) &&
        _adjustReason.trim().isNotEmpty;
  }

  void writeAdjustAmount(String text) {
    if (text != _adjustText) _adjustmentId = null;
    _adjustText = text;
    notifyListeners();
  }

  void writeAdjustReason(String text) {
    if (text != _adjustReason) _adjustmentId = null;
    _adjustReason = text;
    notifyListeners();
  }

  void chooseSubtract(bool value) {
    if (value != _subtract) _adjustmentId = null;
    _subtract = value;
    notifyListeners();
  }

  void chooseResolveReview(bool value) {
    if (value != _resolveReview) _adjustmentId = null;
    _resolveReview = value;
    notifyListeners();
  }

  void _resetAdjust() {
    _adjustmentId = null;
    _adjustText = '';
    _adjustReason = '';
    _subtract = false;
    _resolveReview = false;
  }

  final _subscriptions = <StreamSubscription<void>>[];
  bool _disposed = false;

  ManagedUser? _driver;

  /// `null` mientras carga, si no se pudo leer o si ya no existe.
  ManagedUser? get driver => _driver;

  bool _loaded = false;
  bool get isLoading => !_loaded;

  DriverPause _pause = DriverPause.none;
  DateTime? get pausedUntil =>
      _pause.remaining(now) > Duration.zero ? _pause.until : null;

  List<MembershipPayment> _payments = const [];
  List<MembershipPayment> get payments => _payments;

  int? _tripCount;
  int? _reportCount;

  /// `null` mientras carga o si no se pudo leer.
  int? get tripCount => _tripCount;
  int? get reportCount => _reportCount;

  /// Solo las de las últimas 24 horas: los viajes cancelados no se conservan.
  int get cancellations => _pause.recentCancellations(now);

  void _listen<T>(Stream<T> stream, ValueChanged<T> onValue) =>
      _subscriptions.add(
        stream.listen(
          (value) {
            onValue(value);
            notifyListeners();
          },
          onError: (Object e, StackTrace st) {
            ErrorReporter.report(e, st, reason: 'ficha del conductor');
            _loaded = true;
            notifyListeners();
          },
        ),
      );

  void _onDriver(ManagedUser? driver) {
    final isFirst = _driver == null;
    _driver = driver;
    _loaded = true;
    if (isFirst && driver != null) unawaited(_countReports(driver));
  }

  Future<void> _countTrips(TripRepository trips) async {
    final result = await trips.countCompleted(driverId, asDriver: true);
    if (_disposed) return;
    if (result case Ok(:final value)) _tripCount = value;
    notifyListeners();
  }

  Future<void> _countReports(ManagedUser driver) async {
    final result = await _reports.countAbout(driver.profile.driver.name);
    if (_disposed) return;
    if (result case Ok(:final value)) _reportCount = value;
    notifyListeners();
  }

  /// `false` si no se pudo abrir.
  Future<bool> call() => _externalApps.dial(_driver?.profile.phone ?? '');

  Future<bool> write() => _externalApps.openWhatsApp(
    phone: whatsAppNumber(_driver?.profile.phone ?? ''),
    message: 'Hola ${_driver?.profile.firstName ?? ''}, te escribimos de Ride.',
  );

  @override
  void dispose() {
    _disposed = true;
    act.removeListener(notifyListeners);
    pauseFor.removeListener(notifyListeners);
    adjust.removeListener(notifyListeners);
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
