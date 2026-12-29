import 'dart:async';

import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [WalletRepository] en memoria. Al escuchar emite el último valor.
class FakeWalletRepository implements WalletRepository {
  List<WalletMovement> movements = const [];
  List<Recharge> recharges = const [];
  final commissions = <String, WalletMovement>{};

  /// El desglose con 2,65 % + $700 + IVA (RF-61).
  List<RechargeQuote> quotes = const [
    RechargeQuote(balance: 2000, fee: 1000, amountToPay: 3000),
    RechargeQuote(balance: 5000, fee: 1100, amountToPay: 6100),
    RechargeQuote(balance: 10000, fee: 1200, amountToPay: 11200),
    RechargeQuote(balance: 15000, fee: 1400, amountToPay: 16400),
    RechargeQuote(balance: 20000, fee: 1600, amountToPay: 21600),
  ];

  /// Recargas que ve el administrador (`watchFlagged`).
  List<Recharge> flagged = const [];

  /// Si no es `null`, [quote], [createRecharge] y [adjust] fallan con este
  /// error.
  AppException? error;

  /// Sin red: lo que se pide al servidor no responde.
  bool offline = false;
  final createdRecharges = <int>[];
  final adjustments =
      <({String driverId, int amount, String reason, bool resolveReview})>[];

  /// Lo que responde [adjust]: el ajuste ya estaba aplicado.
  bool repeatedAdjustment = false;

  /// El id de cada intento de [adjust], también los que fallan.
  final adjustmentIds = <String>[];

  final _movements = StreamController<List<WalletMovement>>.broadcast();
  final _recharges = StreamController<List<Recharge>>.broadcast();
  final _commissions = StreamController<void>.broadcast();
  final _flagged = StreamController<List<Recharge>>.broadcast();

  void emitFlagged(List<Recharge> value) => _flagged.add(flagged = value);

  void emitMovements(List<WalletMovement> value) =>
      _movements.add(movements = value);

  void emitRecharges(List<Recharge> value) => _recharges.add(recharges = value);

  void emitCommission(String tripId, WalletMovement value) {
    commissions[tripId] = value;
    _commissions.add(null);
  }

  @override
  Stream<List<WalletMovement>> watchMovements(
    String uid, {
    int limit = 100,
    bool fromServer = false,
  }) async* {
    if (fromServer) {
      if (offline) await Completer<void>().future;
      final e = error;
      if (e != null) throw e;
    }
    yield movements.take(limit).toList();
    yield* _movements.stream.map((all) => all.take(limit).toList());
  }

  @override
  Stream<List<Recharge>> watchRecharges(String uid) async* {
    yield recharges;
    yield* _recharges.stream;
  }

  @override
  Stream<WalletMovement?> watchCommission(String uid, String tripId) async* {
    yield commissions[tripId];
    yield* _commissions.stream.map((_) => commissions[tripId]);
  }

  String? dismissed;

  @override
  Future<Result<String?>> dismissedRecharge() async => Result.ok(dismissed);

  @override
  Future<Result<void>> dismissRecharge(String reference) async {
    dismissed = reference;
    return const Result.ok(null);
  }

  @override
  Future<Result<List<RechargeQuote>>> quote() async {
    final e = error;
    return e != null ? Result.error(e) : Result.ok(quotes);
  }

  @override
  Future<Result<String>> createRecharge(int balance) async {
    final e = error;
    if (e != null) return Result.error(e);
    createdRecharges.add(balance);
    return Result.ok(
      'https://checkout.wompi.co/p/?reference=ref_${createdRecharges.length}',
    );
  }

  @override
  Future<Result<bool>> adjust({
    required String driverId,
    required int amount,
    required String reason,
    required String adjustmentId,
    bool resolveReview = false,
  }) async {
    adjustmentIds.add(adjustmentId);
    final e = error;
    if (e != null) return Result.error(e);
    adjustments.add((
      driverId: driverId,
      amount: amount,
      reason: reason,
      resolveReview: resolveReview,
    ));
    return Result.ok(repeatedAdjustment);
  }

  @override
  Stream<List<Recharge>> watchFlagged() async* {
    yield flagged;
    yield* _flagged.stream;
  }
}
