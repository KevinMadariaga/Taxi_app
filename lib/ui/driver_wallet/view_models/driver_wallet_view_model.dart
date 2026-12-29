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

  /// No le alcanza para aceptar una solicitud.
  bool get lowBalance => _driver?.lowBalance ?? false;

  /// Lo que puede cobrar en carreras antes de que el saldo llegue a $0.
  int get coveredFares =>
      (balance ?? 0) * 100 ~/ DriverStatus.commissionPercent;
  bool get firstTripPending => _driver?.firstTripPending ?? false;

  List<WalletMovement>? movements;
  bool movementsFailed = false;

  // ponytail: cada página vuelve a leer las anteriores; un cursor si algún
  // conductor revisa miles.
  static const _movementsPage = 100;
  int _movementsLimit = _movementsPage;
  StreamSubscription<Object?>? _movementsSub;
  StreamSubscription<Object?>? _olderSub;
  Timer? _olderTimeout;
  bool get loadingOlder => _olderSub != null;
  bool olderFailed = false;

  /// El cobro en revisión sigue sin resolver.
  bool get reviewOpen => _driver?.pendingReview ?? false;

  /// La última lectura llegó al tope: puede haber más viejos.
  bool get hasOlderMovements => (movements?.length ?? 0) >= _movementsLimit;

  void loadOlderMovements() {
    final uid = userId;
    if (uid == null || loadingOlder || !hasOlderMovements) return;
    olderFailed = false;
    final limit = _movementsLimit + _movementsPage;
    // La lista de ahora sigue viva hasta que llegue la más larga. Solo vale la
    // del servidor: la guardada en el teléfono parecería el final.
    _olderTimeout = Timer(const Duration(seconds: 15), _failOlder);
    // Se compara la suscripción: la ya promovida sigue llegando mientras carga
    // la página siguiente y no debe ocupar su lugar.
    late final StreamSubscription<Object?> sub;
    sub = _wallet.watchMovements(uid, limit: limit, fromServer: true).listen((
      value,
    ) {
      if (identical(_olderSub, sub)) {
        _olderTimeout?.cancel();
        _movementsSub?.cancel();
        _movementsSub = _olderSub;
        _olderSub = null;
        _movementsLimit = limit;
      }
      movements = value;
      _notify();
    }, onError: (Object _) => _failOlder());
    _olderSub = sub;
    _notify();
  }

  /// Sin efecto si la lista más larga ya había llegado.
  void _failOlder() {
    if (!loadingOlder) return;
    _cancelOlder();
    olderFailed = true;
    _notify();
  }

  void _cancelOlder() {
    _olderTimeout?.cancel();
    _olderSub?.cancel();
    _olderSub = null;
  }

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
  /// Uno anterior al último aprobado solo cuenta si Wompi lo está procesando:
  /// si no, se dejó sin pagar y se pagó otro.
  Recharge? get pendingRecharge {
    var paidLater = false;
    for (final r in recharges) {
      if (r.inProgress && (r.paying || !paidLater)) return r;
      if (r.status == RechargeStatus.approved) paidLater = true;
    }
    return null;
  }

  /// `null` hasta leerlo: así un aviso ya cerrado no aparece un instante.
  ({String? reference})? _dismissed;

  /// El último abono se rechazó o venció sin pagarse (RF-28) y no se ha
  /// cerrado su aviso.
  Recharge? get failedRecharge {
    final last = recharges.firstOrNull;
    final dismissed = _dismissed;
    return last != null &&
            dismissed != null &&
            dismissed.reference != last.reference &&
            (last.status == RechargeStatus.rejected ||
                last.status == RechargeStatus.expired)
        ? last
        : null;
  }

  void dismissFailedRecharge() {
    final failed = failedRecharge;
    if (failed == null) return;
    _dismissed = (reference: failed.reference);
    _notify();
    // Si no se guarda, el aviso vuelve a salir al entrar otra vez.
    _wallet.dismissRecharge(failed.reference);
  }

  Future<void> _loadDismissed() async {
    final result = await _wallet.dismissedRecharge();
    _dismissed ??= (
      reference: switch (result) {
        Ok(:final value) => value,
        Error() => null,
      },
    );
    _notify();
  }

  void start() {
    _listen();
    _loadDismissed();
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
      _status
          .watch(uid)
          .listen(
            (value) {
              _driver = value;
              statusFailed = false;
              _notify();
            },
            onError: (Object _) {
              // Con el saldo ya a la vista, perder la conexión no lo quita.
              if (_driver == null) statusFailed = true;
              _notify();
            },
          ),
      // Sin las recargas solo falta el aviso de pago en proceso.
      _wallet.watchRecharges(uid).listen((value) {
        recharges = value;
        _notify();
      }, onError: (Object _) {}),
    ]);
    _listenMovements(uid);
  }

  void _listenMovements(String uid) {
    _cancelOlder();
    olderFailed = false;
    _movementsSub?.cancel();
    _movementsSub = _wallet
        .watchMovements(uid, limit: _movementsLimit)
        .listen(
          (value) {
            movements = value;
            movementsFailed = false;
            _notify();
          },
          onError: (Object _) {
            if (movements == null) movementsFailed = true;
            _notify();
          },
        );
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
    _cancelOlder();
    _movementsSub?.cancel();
    loadQuotes.removeListener(_notify);
    pay.removeListener(_notify);
    super.dispose();
  }
}
