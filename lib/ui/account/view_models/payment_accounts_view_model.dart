import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/utils/command.dart';

/// "Datos de cobro": dónde le pagan al conductor (Nequi y transferencia).
class PaymentAccountsViewModel extends ChangeNotifier {
  PaymentAccountsViewModel({
    required String userId,
    required this.initial,
    required UserRepository users,
  }) {
    save = Command1((accounts) => users.savePaymentAccounts(userId, accounts))
      ..addListener(notifyListeners);
  }

  final PaymentAccounts initial;
  late final Command1<void, PaymentAccounts> save;

  bool hasChanges(PaymentAccounts accounts) =>
      !mapEquals(accounts.toMap(), initial.toMap());

  @override
  void dispose() {
    save.removeListener(notifyListeners);
    super.dispose();
  }
}
