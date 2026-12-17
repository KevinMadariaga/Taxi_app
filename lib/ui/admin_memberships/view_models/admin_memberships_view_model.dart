import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/membership/membership_repository.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/utils/colombia_time.dart';
import 'package:taxi_app/utils/command.dart';

enum MembershipGroup { expiring, expired, active }

/// Membresías por vencer, vencidas y activas, y los pagos del mes.
class AdminMembershipsViewModel extends ChangeNotifier {
  AdminMembershipsViewModel({
    required ManagedUserRepository users,
    required MembershipRepository memberships,
    DateTime Function()? now,
  }) : _users = users,
       _memberships = memberships,
       _now = now ?? DateTime.now {
    remind = Command0(
      () => _memberships.remind([for (final d in drivers) d.id]),
    )..addListener(notifyListeners);
    _listen();
  }

  final ManagedUserRepository _users;
  final MembershipRepository _memberships;
  final DateTime Function() _now;
  DateTime get now => _now();

  /// Les avisa a los de la lista que se está viendo.
  late final Command0<int> remind;

  final _subscriptions = <StreamSubscription<void>>[];
  List<ManagedUser>? _all;
  bool _failed = false;

  bool get isLoading => _all == null && !_failed;
  bool get failed => _all == null && _failed;

  List<MembershipPayment> _payments = const [];

  /// Los del mes, del más reciente al más viejo.
  List<MembershipPayment> get payments => _payments;
  int get monthTotal => _payments.fold(0, (sum, p) => sum + p.amount);

  void _listen() {
    _subscriptions
      ..add(
        _users.watchDrivers().listen((users) {
          _all = users;
          notifyListeners();
        }, onError: _onError),
      )
      ..add(
        _memberships.watchPaymentsSince(_monthStart()).listen((payments) {
          _payments = payments;
          notifyListeners();
        }, onError: _reportError),
      );
  }

  /// Medianoche del día 1 en Colombia (UTC−5).
  DateTime _monthStart() {
    final today = colombiaTime(now);
    return DateTime.utc(today.year, today.month, 1, 5);
  }

  void _onError(Object e, StackTrace st) {
    _reportError(e, st);
    _failed = true;
    notifyListeners();
  }

  void _reportError(Object e, StackTrace st) =>
      ErrorReporter.report(e, st, reason: 'membresías del admin');

  void _cancel() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }

  void retry() {
    _cancel();
    _failed = false;
    _listen();
    notifyListeners();
  }

  MembershipGroup _group = MembershipGroup.expiring;
  MembershipGroup get group => _group;

  void select(MembershipGroup value) {
    _group = value;
    notifyListeners();
  }

  List<ManagedUser> get drivers => driversIn(_group);

  /// La que vence antes, primero; en las vencidas, la más reciente.
  List<ManagedUser> driversIn(MembershipGroup group) {
    final found = [
      for (final user in _all ?? const <ManagedUser>[])
        if (user.isDriver &&
            !user.isDisabled &&
            switch (group) {
              MembershipGroup.expiring => user.isExpiringAt(now),
              MembershipGroup.active => user.profile.driver.hasMembershipAt(
                now,
              ),
              MembershipGroup.expired =>
                !user.profile.driver.hasMembershipAt(now) &&
                    user.profile.driver.membershipExpiresAt != null,
            })
          user,
    ];
    found.sort((a, b) {
      final order = newestFirst(
        a.profile.driver.membershipExpiresAt,
        b.profile.driver.membershipExpiresAt,
      );
      return group == MembershipGroup.expired ? order : -order;
    });
    return found;
  }

  @override
  void dispose() {
    remind.removeListener(notifyListeners);
    _cancel();
    super.dispose();
  }
}
