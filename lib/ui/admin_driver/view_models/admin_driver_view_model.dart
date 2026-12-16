import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/membership/membership_repository.dart';
import 'package:taxi_app/data/repositories/report/report_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/phone.dart';
import 'package:taxi_app/utils/result.dart';

enum DriverAction { revokeMembership, removeDriver, disable, enable }

/// Todo lo de un conductor en un solo lugar: datos, membresía, pagos y las
/// acciones del administrador.
class AdminDriverViewModel extends ChangeNotifier {
  AdminDriverViewModel({
    required this.driverId,
    required AuthRepository auth,
    required ManagedUserRepository users,
    required DriverPauseRepository pauses,
    required MembershipRepository memberships,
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
        DriverAction.revokeMembership => memberships.revoke(driverId),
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

    _listen(users.watch(driverId), _onDriver);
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

  bool get isBusy => act.running || pauseFor.running;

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
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
