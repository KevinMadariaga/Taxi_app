import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/services/firestore_fields.dart';
import 'package:taxi_app/data/services/functions/callable.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// Saldo para comisiones de carreras: movimientos
/// (`conductores_estado/{uid}/movimientos`), recargas (`recargas`) y las
/// funciones de Wompi. Todo lo escribe el servidor: la app no decide montos
/// ni firmas (RF-47).
class WalletService {
  WalletService({FirebaseFirestore? firestore, CallFunction? call})
    : _firestore = firestore,
      _call = call;

  final FirebaseFirestore? _firestore;
  final CallFunction? _call;

  static const _rechargesLimit = 20;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _movements(String uid) =>
      _db.collection('conductores_estado').doc(uid).collection('movimientos');

  /// Del más reciente al más viejo; los últimos [limit].
  /// [fromServer]: no emite lo guardado en el teléfono; sin red, nada.
  Stream<List<WalletMovement>> watchMovements(
    String uid, {
    int limit = 100,
    bool fromServer = false,
  }) => _movements(uid)
      .orderBy('creadoEn', descending: true)
      .limit(limit)
      .snapshots(includeMetadataChanges: fromServer)
      .skipWhile((snap) => fromServer && snap.metadata.isFromCache)
      .map((snap) => [for (final d in snap.docs) _movement(d.id, d.data())]);

  /// Lo que se cobró por [tripId] (RF-15); `null` hasta que el servidor cobra.
  Stream<WalletMovement?> watchCommission(String uid, String tripId) =>
      _movements(uid)
          .doc('comision_$tripId')
          .snapshots()
          .map((d) => d.exists ? _movement(d.id, d.data()!) : null);

  /// Las del conductor, de la más reciente a la más vieja (índice
  /// `conductorId` + `creadoEn` en `firestore.indexes.json`).
  Stream<List<Recharge>> watchRecharges(String uid) => _db
      .collection('recargas')
      .where('conductorId', isEqualTo: uid)
      .orderBy('creadoEn', descending: true)
      .limit(_rechargesLimit)
      .snapshots()
      .map((snap) => [for (final d in snap.docs) _recharge(d.id, d.data())]);

  /// Para el administrador, de todos los conductores: las que el servidor
  /// dejó por revisar o que tuvieron un segundo pago o una reversión aunque
  /// estén aprobadas (RF-26, RF-29, RF-30). Dos consultas de un solo campo
  /// (sin índice compuesto); se juntan y ordenan aquí.
  Stream<List<Recharge>> watchFlagged() {
    final byStatus = _db
        .collection('recargas')
        .where('estado', isEqualTo: 'revisar')
        .limit(_flaggedLimit)
        .snapshots();
    final byFlag = _db
        .collection('recargas')
        .where('marcas', arrayContainsAny: _adminFlags)
        .limit(_flaggedLimit)
        .snapshots();
    return _combine(byStatus, byFlag, (a, b) {
      final all = {
        for (final d in [...a.docs, ...b.docs]) d.id: _recharge(d.id, d.data()),
      }.values.toList();
      final old = DateTime.fromMillisecondsSinceEpoch(0);
      return all
        ..sort((x, y) => (y.createdAt ?? old).compareTo(x.createdAt ?? old));
    });
  }

  static const _flaggedLimit = 50;
  static const _adminFlags = ['segunda_transaccion', 'revertida'];

  /// Emite cuando las dos ya llegaron, y después con cada cambio.
  static Stream<R> _combine<A, B, R>(
    Stream<A> first,
    Stream<B> second,
    R Function(A, B) join,
  ) {
    late StreamController<R> out;
    StreamSubscription<A>? subA;
    StreamSubscription<B>? subB;
    A? a;
    B? b;
    void emit() {
      if (a != null && b != null) out.add(join(a as A, b as B));
    }

    out = StreamController<R>(
      onListen: () {
        subA = first.listen((v) {
          a = v;
          emit();
        }, onError: out.addError);
        subB = second.listen((v) {
          b = v;
          emit();
        }, onError: out.addError);
      },
      onCancel: () async {
        await subA?.cancel();
        await subB?.cancel();
      },
    );
    return out.stream;
  }

  /// Suma o resta saldo (RF-33). Lo aplica el servidor: no baja de $0 y
  /// guarda quién y cuándo. [resolveReview] quita el cobro por revisar. Con el
  /// mismo [adjustmentId] se aplica una sola vez.
  /// `true` si ese ajuste ya estaba aplicado y no se hizo otro.
  Future<bool> adjust({
    required String driverId,
    required int amount,
    required String reason,
    required String adjustmentId,
    bool resolveReview = false,
  }) async {
    final data = await invokeFunction(
      _call,
      'ajustarSaldo',
      {
        'conductorId': driverId,
        'monto': amount,
        'motivo': reason.trim(),
        'ajusteId': adjustmentId,
        'resolverRevision': resolveReview,
      },
      fallback: 'No se pudo ajustar el saldo. Intenta de nuevo.',
    );
    return data is Map && data['repetido'] == true;
  }

  Future<List<RechargeQuote>> quote() async {
    final data = await invokeFunction(
      _call,
      'cotizarRecargas',
      const {},
      fallback: 'No se pudieron cargar los abonos. Intenta de nuevo.',
    );
    if (data case {'recargas': final List list}) {
      return [
        for (final q in list.whereType<Map>())
          RechargeQuote(
            balance: intField(q['saldo']) ?? 0,
            fee: intField(q['costo']) ?? 0,
            amountToPay: intField(q['montoPagar']) ?? 0,
          ),
      ];
    }
    throw const AppException(_badResponse);
  }

  /// [balance]: una de las cinco recargas (el servidor rechaza otra).
  /// Devuelve el enlace del pago en Wompi.
  Future<String> createRecharge(int balance) async {
    final data = await invokeFunction(
      _call,
      'crearRecarga',
      {'saldo': balance},
      fallback: 'No se pudo iniciar el abono. Intenta de nuevo.',
    );
    if (data case {'referencia': String _, 'url': final String url}) return url;
    throw const AppException(_badResponse);
  }

  static const _badResponse =
      'El servidor respondió algo inesperado. Intenta de nuevo.';

  static const _dismissedKey = 'abono_fallido_cerrado';

  /// El último abono fallido cuyo aviso se cerró, en este teléfono.
  Future<String?> readDismissedRecharge() async =>
      (await SharedPreferences.getInstance()).getString(_dismissedKey);

  Future<void> saveDismissedRecharge(String reference) async =>
      (await SharedPreferences.getInstance()).setString(
        _dismissedKey,
        reference,
      );

  static WalletMovement _movement(String id, Map<String, dynamic> d) =>
      WalletMovement(
        id: id,
        type: switch (d['tipo']) {
          'recarga' => WalletMovementType.recharge,
          'bono' => WalletMovementType.bonus,
          'comision' => WalletMovementType.commission,
          'primera_carrera' => WalletMovementType.firstTrip,
          'abono_carrera_gratis' => WalletMovementType.freeTripCredit,
          'ajuste' => WalletMovementType.adjustment,
          _ => WalletMovementType.other,
        },
        amount: intField(d['monto']) ?? 0,
        balanceAfter: intField(d['saldoResultante']),
        tripId: stringField(d['solicitudId']),
        tripFare: intField(d['valorCarrera']),
        percentage: intField(d['porcentaje']),
        absorbedByRide: intField(d['asumidoPorRide']) ?? 0,
        reference: stringField(d['referencia']),
        reason: stringField(d['motivo']),
        createdAt: dateField(d['creadoEn']),
        underReview: d['revisar'] == true,
      );

  static Recharge _recharge(String id, Map<String, dynamic> d) => Recharge(
    reference: id,
    driverId: stringField(d['conductorId']) ?? '',
    balance: intField(d['saldo']) ?? 0,
    amountToPay: intField(d['montoPagar']) ?? 0,
    status: switch (d['estado']) {
      'aprobada' => RechargeStatus.approved,
      'rechazada' => RechargeStatus.rejected,
      'vencida' => RechargeStatus.expired,
      'revisar' => RechargeStatus.review,
      _ => RechargeStatus.pending,
    },
    paying: switch (d['transacciones']) {
      final Map<Object?, Object?> all => all.containsValue('PENDING'),
      _ => false,
    },
    flags: [
      if (d['marcas'] case final List marks) ...marks.whereType<String>(),
    ],
    createdAt: dateField(d['creadoEn']),
  );
}
