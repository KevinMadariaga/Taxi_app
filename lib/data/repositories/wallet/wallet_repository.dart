import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/utils/result.dart';

/// Saldo para comisiones de carreras: movimientos, recargas y pagos con
/// Wompi. El saldo actual está en `DriverStatus.balance`.
abstract class WalletRepository {
  /// Del más reciente al más viejo; los últimos [limit].
  /// [fromServer]: no emite lo guardado en el teléfono; sin red, nada.
  Stream<List<WalletMovement>> watchMovements(
    String uid, {
    int limit = 100,
    bool fromServer = false,
  });

  /// Comisión cobrada por [tripId]; `null` hasta que el servidor la cobra.
  Stream<WalletMovement?> watchCommission(String uid, String tripId);

  /// De la más reciente a la más vieja.
  Stream<List<Recharge>> watchRecharges(String uid);

  /// Referencia del último abono fallido cuyo aviso se cerró en este teléfono.
  Future<Result<String?>> dismissedRecharge();

  Future<Result<void>> dismissRecharge(String reference);

  /// Las recargas con el desglose del servidor.
  Future<Result<List<RechargeQuote>>> quote();

  /// Crea el pago de la recarga de [balance] y devuelve el enlace de Wompi.
  Future<Result<String>> createRecharge(int balance);

  /// Administrador: suma ([amount] > 0) o resta saldo con motivo (RF-33).
  /// [resolveReview] también resuelve el cobro por revisar. Repetirlo con el
  /// mismo [adjustmentId] (se perdió la respuesta) no lo aplica dos veces y
  /// responde `true`.
  Future<Result<bool>> adjust({
    required String driverId,
    required int amount,
    required String reason,
    required String adjustmentId,
    bool resolveReview = false,
  });

  /// Administrador: recargas por revisar, con segundo pago o revertidas, de
  /// todos los conductores, de la más reciente a la más vieja.
  Stream<List<Recharge>> watchFlagged();
}
