import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/app_feedback/app_feedback_repository.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Resumen del viaje terminado y la calificación, obligatoria para los dos: el
/// cliente al conductor y el conductor al cliente (esta, una sola vez).
class TripSummaryViewModel extends ChangeNotifier {
  TripSummaryViewModel({
    required this.tripId,
    required this.asDriver,
    this.pending = false,
    required TripRepository trips,
    required TripAlertsRepository alerts,
    required AppFeedbackRepository feedback,
    required AuthRepository auth,
    required WalletRepository wallet,
  }) : _trips = trips,
       _alerts = alerts,
       _feedback = feedback,
       _auth = auth,
       _wallet = wallet {
    submit = Command0(_submit)..addListener(_notify);
    sendFeedback = Command1(_sendFeedback);
  }

  final String tripId;
  final bool asDriver;

  /// Se abrió después para calificarlo: el aviso de que terminó ya salió.
  final bool pending;
  final TripRepository _trips;
  final TripAlertsRepository _alerts;
  final AppFeedbackRepository _feedback;
  final AuthRepository _auth;
  final WalletRepository _wallet;

  /// Guarda la calificación. Antes, [validate].
  late final Command0<void> submit;
  late final Command1<void, ({int stars, String message})> sendFeedback;

  StreamSubscription<Trip>? _sub;
  StreamSubscription<WalletMovement?>? _commissionSub;
  bool _disposed = false;
  bool _edited = false;

  /// `null` mientras carga o si no se pudo leer.
  Trip? trip;
  bool loadFailed = false;

  /// Lo que se cobró al conductor por este viaje (RF-15); `null` hasta que el
  /// servidor lo cobra, y siempre para el cliente.
  WalletMovement? commission;

  /// 0 = sin elegir.
  int stars = 0;
  String comment = '';
  bool commentMissing = false;

  /// El conductor ya calificó este viaje: las reglas no dejan cambiarlo.
  bool get alreadyRated => asDriver && trip?.ratingByDriver != null;

  bool get needsComment => stars > 0 && stars < 3;

  bool get canSubmit => alreadyRated || stars > 0;

  TripParty get otherParty =>
      (asDriver ? trip?.client : trip?.driver) ?? const TripParty();

  void start() {
    if (!pending) {
      unawaited(_alerts.tripFinished(tripId, asDriver: asDriver));
    }
    load();
    final uid = _auth.currentUserId;
    if (asDriver && uid != null) {
      _commissionSub = _wallet.watchCommission(uid, tripId).listen((value) {
        commission = value;
        _notify();
      }, onError: (Object _) {});
    }
  }

  void load() {
    _sub?.cancel();
    loadFailed = false;
    _notify();
    _sub = _trips
        .watch(tripId)
        .listen(_onTrip, onError: (Object _) => _onLoadFailed());
  }

  void _onTrip(Trip value) {
    // Sin estado: el documento no existe o aún no llega del servidor.
    if (value.status.isEmpty) return _onLoadFailed();
    trip = value;
    loadFailed = false;
    final saved = asDriver ? value.ratingByDriver : value.ratingByClient;
    if (saved != null && saved.stars > 0 && !_edited) {
      stars = saved.stars.round().clamp(1, 5);
      comment = saved.comment;
    }
    _notify();
  }

  void _onLoadFailed() {
    // Con el resumen ya a la vista, perder la conexión no lo quita.
    if (trip != null) return;
    loadFailed = true;
    _notify();
  }

  void setStars(int value) {
    if (stars == value) return;
    stars = value;
    _edited = true;
    commentMissing = false;
    _notify();
  }

  void setComment(String value) {
    comment = value;
    _edited = true;
    if (!commentMissing) return;
    commentMissing = false;
    _notify();
  }

  /// `false` si faltan las estrellas o el comentario de una mala calificación.
  bool validate() {
    commentMissing = !alreadyRated && needsComment && comment.trim().isEmpty;
    _notify();
    return canSubmit && !commentMissing;
  }

  Future<Result<void>> _submit() async {
    if (alreadyRated) return const Result.ok(null);
    return _trips.rate(
      tripId,
      TripRating(stars.toDouble(), needsComment ? comment.trim() : ''),
      asDriver: asDriver,
    );
  }

  /// Toca preguntar "¿Qué opinas de Ride?" al salir de este viaje.
  Future<bool> shouldAskFeedback() => _feedback.takeTurn(asDriver: asDriver);

  Future<Result<void>> _sendFeedback(({int stars, String message}) input) =>
      _feedback.send(
        userId: _auth.currentUserId ?? '',
        asDriver: asDriver,
        stars: input.stars,
        message: input.message,
      );

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _commissionSub?.cancel();
    submit.removeListener(_notify);
    super.dispose();
  }
}
