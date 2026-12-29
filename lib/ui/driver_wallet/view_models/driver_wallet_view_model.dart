import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// "Mis comisiones": saldo para comisiones de carreras, recargas con Wompi y
/// movimientos. Todo lo que se muestra viene del servidor: volver del pago no
/// suma nada hasta que el servidor lo confirma (RF-50).
class DriverWalletViewModel extends ChangeNotifier {
  DriverWalletViewModel({
    required AuthRepository auth,
    required DriverStatusRepository status,
    required WalletRepository wallet,
    required ExternalAppsRepository externalApps,
  }) : _status = status,
       _wallet = wallet,
       _externalApps = externalApps,
       userId = auth.currentUserId {
    loadQuotes = Command0(_loadQuotes)..addListener(_notify);
    pay = Command0(_pay)..addListener(_notify);
  }

  final String? userId;
  final DriverStatusRepository _status;
  final WalletRepository _wallet;
  final ExternalAppsRepository _externalApps;

  /// Las recargas con el desglose del servidor (RF-61). Hoy, cinco.
  late final Command0<List<RechargeQuote>> loadQuotes;

  /// Crea el pago de [selected] y lo abre en el navegador (RF-48).
  late final Command0<void> pay;

  final _subs = <StreamSubscription<Object?>>[];
  bool _disposed = false;

  DriverStatus? _driver;
  bool statusFailed = false;

  /// `null` mientras carga.
  int? get balance => _driver?.balance;
  bool get firstTripPending => _driver?.firstTripPending ?? false;

  List<WalletMovement>? movements;
  bool movementsFailed = false;

  /// De la más reciente a la más vieja.
  List<Recharge> recharges = const [];

  int? _selectedBalance;

  /// Elegida al abrir (D-13): la del medio, no la de peor proporción de costo.
  static const _defaultBalance = 10000;

  List<RechargeQuote> get quotes => switch (loadQuotes.result) {
    Ok(:final value) => value,
    _ => const [],
  };

  RechargeQuote? get selected =>
      quotes.where((q) => q.balance == _selectedBalance).firstOrNull;

  /// "Pago en proceso" (RF-27): se advierte antes de iniciar otro.
  Recharge? get pendingRecharge =>
      recharges.where((r) => r.inProgress).firstOrNull;

  /// La última recarga se rechazó o venció sin pagarse (RF-28).
  Recharge? get failedRecharge {
    final last = recharges.firstOrNull;
    return last != null &&
            (last.status == RechargeStatus.rejected ||
                last.status == RechargeStatus.expired)
        ? last
        : null;
  }

  void start() {
    _listen();
    loadQuotes.execute();
  }

  /// Vuelve a leer lo que falló.
  void retry() {
    _listen();
    if (loadQuotes.error) loadQuotes.execute();
  }

  void select(int balance) {
    _selectedBalance = balance;
    _notify();
  }

  void _listen() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    statusFailed = false;
    movementsFailed = false;
    _notify();
    final uid = userId;
    if (uid == null) {
      statusFailed = true;
      return;
    }
    _subs.addAll([
      _status.watch(uid).listen((value) {
        _driver = value;
        statusFailed = false;
        _notify();
      }, onError: (Object _) => _fail(status: true)),
      _wallet.watchMovements(uid).listen((value) {
        movements = value;
        movementsFailed = false;
        _notify();
      }, onError: (Object _) => _fail(status: false)),
      // Sin las recargas solo falta el aviso de pago en proceso.
      _wallet.watchRecharges(uid).listen((value) {
        recharges = value;
        _notify();
      }, onError: (Object _) {}),
    ]);
  }

  void _fail({required bool status}) {
    // Con el saldo ya a la vista, perder la conexión no lo quita.
    if (status && _driver == null) statusFailed = true;
    if (!status && movements == null) movementsFailed = true;
    _notify();
  }

  Future<Result<List<RechargeQuote>>> _loadQuotes() async {
    final result = await _wallet.quote();
    if (result case Ok(:final value) when value.isEmpty) {
      return const Result.error(
        AppException(
          'Los abonos no están disponibles en este momento. Intenta más '
          'tarde.',
        ),
      );
    }
    if (result case Ok(:final value) when selected == null) {
      _selectedBalance = value
          .map((q) => q.balance)
          .firstWhere(
            (b) => b == _defaultBalance,
            orElse: () => value.first.balance,
          );
    }
    return result;
  }

  Future<Result<void>> _pay() async {
    final quote = selected;
    if (quote == null) {
      return const Result.error(AppException('Elige un abono.'));
    }
    final result = await _wallet.createRecharge(quote.balance);
    switch (result) {
      case Error(:final error):
        return Result.error(error);
      case Ok(:final value):
        final url = Uri.tryParse(value);
        if (url != null && await _externalApps.openLink(url)) {
          return const Result.ok(null);
        }
        return const Result.error(
          AppException(
            'No se pudo abrir el pago en el navegador. Intenta de nuevo.',
          ),
        );
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      s.cancel();
    }
    loadQuotes.removeListener(_notify);
    pay.removeListener(_notify);
    super.dispose();
  }
}
