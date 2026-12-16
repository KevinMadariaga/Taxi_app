import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/membership/membership_repository.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/utils/command.dart';

/// Aprobar o renovar la membresía de un conductor: cuántos días y cuánto pagó.
class AdminActivationViewModel extends ChangeNotifier {
  AdminActivationViewModel({
    required this.driver,
    required AuthRepository auth,
    required MembershipRepository memberships,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    approve = Command0(
      () => memberships.activate(
        driver,
        days: _days,
        amount: _amount!,
        adminId: auth.currentUserId ?? '',
      ),
    );
  }

  static const suggestedDays = [7, 15, 30];
  static const maxDays = 365;

  /// Con lo que tenía al abrir la pantalla: si cambia el comprobante mientras
  /// se revisa, se aprueba lo que se vio.
  final ManagedUser driver;
  final DateTime Function() _now;

  late final Command0<void> approve;

  bool get isRenewal => driver.profile.driver.hasMembershipAt(_now());

  int _days = 30;
  int get days => _days;

  bool _isCustom = false;

  /// Eligió "Otro" y escribe los días.
  bool get isCustom => _isCustom;

  void chooseDays(int days) {
    _days = days;
    _isCustom = false;
    notifyListeners();
  }

  void chooseCustom() {
    _isCustom = true;
    notifyListeners();
  }

  void writeDays(String text) {
    _days = int.tryParse(text.trim()) ?? 0;
    notifyListeners();
  }

  bool get hasValidDays => _days > 0 && _days <= maxDays;

  int? _amount;

  void writeAmount(String text) {
    _amount = int.tryParse(text.replaceAll(RegExp('[^0-9]'), ''));
    notifyListeners();
  }

  /// 0 es válido (una cortesía), pero hay que escribirlo: en blanco suele ser
  /// un olvido.
  bool get hasAmount => _amount != null;

  bool get canApprove => hasValidDays && hasAmount;

  /// `null` si los días escritos no valen.
  DateTime? get endsAt => !hasValidDays
      ? null
      : membershipEnd(
          days: _days,
          now: _now(),
          currentEnd: isRenewal
              ? driver.profile.driver.membershipExpiresAt
              : null,
        );
}
