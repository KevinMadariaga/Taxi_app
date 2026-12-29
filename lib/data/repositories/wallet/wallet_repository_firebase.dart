import 'package:taxi_app/data/services/wallet/wallet_service.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/utils/result.dart';

import 'wallet_repository.dart';

class WalletRepositoryFirebase implements WalletRepository {
  WalletRepositoryFirebase({required WalletService service})
    : _service = service;

  final WalletService _service;

  @override
  Stream<List<WalletMovement>> watchMovements(
    String uid, {
    int limit = 100,
    bool fromServer = false,
  }) => _service.watchMovements(uid, limit: limit, fromServer: fromServer);

  @override
  Stream<WalletMovement?> watchCommission(String uid, String tripId) =>
      _service.watchCommission(uid, tripId);

  @override
  Stream<List<Recharge>> watchRecharges(String uid) =>
      _service.watchRecharges(uid);

  @override
  Future<Result<String?>> dismissedRecharge() =>
      guardResult(_service.readDismissedRecharge);

  @override
  Future<Result<void>> dismissRecharge(String reference) =>
      guardResult(() => _service.saveDismissedRecharge(reference));

  @override
  Future<Result<List<RechargeQuote>>> quote() => guardResult(_service.quote);

  @override
  Future<Result<String>> createRecharge(int balance) =>
      guardResult(() => _service.createRecharge(balance));

  @override
  Future<Result<bool>> adjust({
    required String driverId,
    required int amount,
    required String reason,
    required String adjustmentId,
    bool resolveReview = false,
  }) => guardResult(
    () => _service.adjust(
      driverId: driverId,
      amount: amount,
      reason: reason,
      adjustmentId: adjustmentId,
      resolveReview: resolveReview,
    ),
  );

  @override
  Stream<List<Recharge>> watchFlagged() => _service.watchFlagged();
}
