import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/managed_user.dart' show ManagedUser;
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Revisiones de identidad por hacer, de la más antigua a la más reciente
/// (RF-15). Nombre y vehículo salen del perfil del conductor.
class AdminIdentityListViewModel extends ChangeNotifier {
  AdminIdentityListViewModel({
    required IdentityRepository identity,
    required ManagedUserRepository users,
  }) : _identity = identity,
       _users = users {
    _listen();
  }

  final IdentityRepository _identity;
  final ManagedUserRepository _users;
  final _subscriptions = <StreamSubscription<void>>[];

  List<IdentityReview>? _reviews;
  Map<String, ManagedUser> _drivers = const {};
  bool _failed = false;

  bool get isLoading => _reviews == null && !_failed;
  bool get failed => _failed;
  List<IdentityReview> get reviews => _reviews ?? const [];

  ManagedUser? driverOf(String driverId) => _drivers[driverId];

  void _listen() {
    _subscriptions.addAll([
      _identity.watchPending().listen((value) {
        _reviews = value;
        _failed = false;
        notifyListeners();
      }, onError: _onError),
      _users.watchDrivers().listen((value) {
        _drivers = {for (final user in value) user.id: user};
        notifyListeners();
      }, onError: _onError),
    ]);
  }

  void _onError(Object e, StackTrace st) {
    ErrorReporter.report(e, st, reason: 'revisiones de identidad');
    _failed = true;
    notifyListeners();
  }

  void retry() {
    _cancel();
    _failed = false;
    _reviews = null;
    notifyListeners();
    _listen();
  }

  void _cancel() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }
}

/// Cómo terminó la revisión: la pantalla se cierra y lo muestra.
typedef ReviewOutcome = ({bool ok, String title, String message});

/// Revisar la identidad de un conductor: comparar las fotos y decidir
/// (RF-16 a RF-19), o desbloquearlo (RF-22).
class AdminIdentityReviewViewModel extends ChangeNotifier {
  AdminIdentityReviewViewModel({
    required this.driverId,
    required IdentityRepository identity,
    required ManagedUserRepository users,
    required DriverStatusRepository statuses,
  }) : _identity = identity,
       _users = users,
       _statuses = statuses {
    approve = Command0(
      () => _decide(
        () => identity.approve(
          driverId: driverId,
          submissionId: _review!.submission.id,
        ),
        'Identidad aprobada',
        () => '$_name quedó activado.',
      ),
    )..addListener(_notify);
    reject = Command0(
      () => _decide(
        () => identity.reject(
          driverId: driverId,
          submissionId: _review!.submission.id,
          byPhotos: _byPhotos!,
          reason: _reason.trim(),
        ),
        'Revisión rechazada',
        () => 'Le avisamos a $_name el motivo.',
      ),
    )..addListener(_notify);
    unlock = Command0(
      () => _decide(
        () => identity.unlock(driverId),
        'Conductor desbloqueado',
        () =>
            '$_name puede enviar sus fotos de nuevo, con '
            '${DriverStatus.maxAttempts} intentos.',
      ),
    )..addListener(_notify);
    photos = Command0(() => identity.photoUrls(_review!))..addListener(_notify);
    _listenAll();
  }

  final String driverId;
  final IdentityRepository _identity;
  final ManagedUserRepository _users;
  final DriverStatusRepository _statuses;
  final _subscriptions = <StreamSubscription<void>>[];
  bool _disposed = false;

  late final Command0<void> approve;
  late final Command0<void> reject;
  late final Command0<void> unlock;

  /// URLs de la foto propuesta y de las 3 capturas del envío que se revisa.
  late final Command0<ReviewPhotoUrls> photos;

  ManagedUser? _driver;
  bool _driverLoaded = false;
  DriverStatus? _status;
  IdentityReview? _review;
  List<IdentityDecision> _decisions = const [];
  bool _failed = false;

  ManagedUser? get driver => _driver;
  DriverStatus get status => _status ?? DriverStatus.empty;

  CommissionProgram _program = CommissionProgram.none;

  /// Si para este conductor ya rige la comisión (la general o su fecha del
  /// grupo de prueba): elige "Ya puede recibir" o "Ya puede aceptar".
  bool get commissionMode => _program.activeFor(status, DateTime.now());

  /// El envío "En revisión"; `null` si no tiene.
  IdentityReview? get review => _review;

  /// De la más reciente a la más vieja.
  List<IdentityDecision> get decisions => _decisions;
  bool get failed => _failed;
  bool get isLoading => !_failed && (!_driverLoaded || _status == null);

  bool get isBlocked =>
      _review == null && status.identity == IdentityState.blocked;

  List<String>? get captureUrls => switch (photos.result) {
    Ok(:final value) => value.captures,
    _ => null,
  };

  /// La copia de `referencia.jpg`; la URL del perfil al enviar si no hay
  /// copia o no se pudo leer (esa pudo borrarse al cambiar la foto). `null`
  /// mientras carga.
  String? get proposedPhotoUrl => switch (photos.result) {
    _ when _review?.submission.referencePath == null =>
      _review?.submission.proposedPhotoUrl,
    Ok(:final value) => value.proposed ?? _review?.submission.proposedPhotoUrl,
    Error() => _review?.submission.proposedPhotoUrl,
    null => null,
  };

  String get _name => _driver?.name ?? 'El conductor';

  void _listenAll() {
    _listen(_users.watch(driverId), (value) {
      _driver = value;
      _driverLoaded = true;
    });
    _listen(_statuses.watch(driverId), _onStatus);
    // Si falla, queda el texto de la fase previa: no impide revisar.
    _subscriptions.add(
      _statuses.watchProgram().listen((value) {
        _program = value;
        _notify();
      }, onError: (Object _) {}),
    );
    _listen(_identity.watchDecisions(driverId), (value) => _decisions = value);
  }

  void _listen<T>(Stream<T> stream, ValueChanged<T> onValue) =>
      _subscriptions.add(
        stream.listen(
          (value) {
            onValue(value);
            _notify();
          },
          onError: (Object e, StackTrace st) {
            ErrorReporter.report(e, st, reason: 'revisión de identidad');
            _failed = true;
            _notify();
          },
        ),
      );

  void _onStatus(DriverStatus status) {
    _status = status;
    final seen = _review;
    final now = IdentityReview.of(driverId, status);
    if (seen != null &&
        now?.submission.id != seen.submission.id &&
        !_deciding &&
        _outcome == null) {
      // RF-24: otro administrador decidió, o el conductor cambió su foto.
      _outcome = (
        ok: false,
        title: 'Ya no está pendiente',
        message:
            'Otro administrador la resolvió o el conductor cambió su foto.',
      );
      return;
    }
    if (seen == null && now != null) {
      _review = now;
      unawaited(photos.execute());
    }
  }

  // ── Rechazo ───────────────────────────────────────────────────────────

  bool? _byPhotos;

  /// `null` hasta que elija: por las fotos o por los datos.
  bool? get byPhotos => _byPhotos;

  String _reason = '';

  void chooseByPhotos(bool value) {
    _byPhotos = value;
    notifyListeners();
  }

  void writeReason(String value) {
    _reason = value;
    notifyListeners();
  }

  bool get canReject =>
      _review != null && _byPhotos != null && _reason.trim().isNotEmpty;

  /// Rechazar por las fotos gasta su último intento (RF-21).
  bool get blocksDriver =>
      _byPhotos == true && (_review?.status.attemptsLeft ?? 0) <= 1;

  // ── Decidir ───────────────────────────────────────────────────────────

  bool _deciding = false;
  ReviewOutcome? _outcome;

  /// Al tenerlo, la revisión se cierra.
  ReviewOutcome? get outcome => _outcome;

  /// Sin conexión se queda para reintentar; cualquier otro error (ya se
  /// resolvió, cambió la foto…) deja la revisión sin valor y se cierra.
  Future<Result<void>> _decide(
    Future<Result<void>> Function() run,
    String title,
    String Function() message,
  ) async {
    _deciding = true;
    final result = await run();
    _deciding = false;
    switch (result) {
      case Ok():
        _outcome = (ok: true, title: title, message: message());
      case Error(:final error) when error is! NoConnectionException:
        _outcome = (ok: false, title: 'No se aplicó', message: '$error');
      case Error():
        break;
    }
    _notify();
    return result;
  }

  void retry() {
    _cancel();
    _failed = false;
    notifyListeners();
    _listenAll();
  }

  void _cancel() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel();
    for (final c in [approve, reject, unlock, photos]) {
      c.removeListener(_notify);
    }
    super.dispose();
  }
}
