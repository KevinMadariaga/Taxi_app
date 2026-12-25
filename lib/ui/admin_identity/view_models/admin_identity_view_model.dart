import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/managed_user.dart' show ManagedUser;
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Lo que hay por revisar, de lo más antiguo a lo más reciente (RF-17):
/// fotos de clientes y conductores, registros y tarjetas sueltas. Nombre y
/// vehículo salen del perfil.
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

  /// Los clientes no vienen con los conductores: uno por cuenta.
  // ponytail: una lectura en vivo por cliente pendiente; si la lista pasa de
  // unos cientos, leer los nombres por lotes.
  final _clientSubscriptions = <String, StreamSubscription<void>>{};

  List<IdentityReview>? _reviews;
  Map<String, ManagedUser> _drivers = const {};
  final _clients = <String, ManagedUser>{};
  bool _failed = false;
  bool _disposed = false;

  bool get isLoading => _reviews == null && !_failed;
  bool get failed => _failed;

  ValidationStep? _step;

  /// Qué paso de los conductores se muestra; `null` = todos.
  ValidationStep? get step => _step;

  void setStep(ValidationStep? value) {
    _step = value;
    notifyListeners();
  }

  int countOf(ReviewFilter filter) => filter.count(_reviews ?? const []);

  /// Las de una pestaña; en Conductores, solo las del paso elegido.
  List<IdentityReview> reviewsOf(ReviewFilter filter) => [
    for (final review in _reviews ?? const <IdentityReview>[])
      if (filter.includes(review) &&
          (filter == ReviewFilter.clients ||
              _step == null ||
              review.step == _step))
        review,
  ];

  /// "Moto" o "Carro"; vacío si todavía no se sabe.
  String vehicleText(IdentityReview review) => switch (review.card?.type ??
      review.status.registration?.cardType ??
      driverOf(review.driverId)?.profile.driver.vehicleType) {
    'moto' => 'Moto',
    'carro' => 'Carro',
    _ => '',
  };

  ManagedUser? driverOf(String driverId) =>
      _drivers[driverId] ?? _clients[driverId];

  String nameOf(String id) => driverOf(id)?.name ?? 'Usuario';

  void _listen() {
    _subscriptions.addAll([
      _identity.watchPending().listen((value) {
        _reviews = value;
        _failed = false;
        _watchClients(value);
        _notify();
      }, onError: _onError),
      _users.watchDrivers().listen((value) {
        _drivers = {for (final user in value) user.id: user};
        _notify();
      }, onError: _onError),
    ]);
  }

  void _watchClients(List<IdentityReview> reviews) {
    final ids = {
      for (final r in reviews)
        if (r.role == AccountRole.client) r.driverId,
    };
    for (final id in [..._clientSubscriptions.keys]) {
      if (!ids.contains(id)) _clientSubscriptions.remove(id)!.cancel();
    }
    for (final id in ids) {
      _clientSubscriptions[id] ??= _users.watch(id).listen((user) {
        if (user == null) {
          _clients.remove(id);
        } else {
          _clients[id] = user;
        }
        _notify();
      }, onError: (Object _) {});
    }
  }

  void _onError(Object e, StackTrace st) {
    ErrorReporter.report(e, st, reason: 'revisiones de identidad');
    _failed = true;
    _notify();
  }

  void retry() {
    _cancel();
    _failed = false;
    _reviews = null;
    notifyListeners();
    _listen();
  }

  void _cancel() {
    for (final subscription in [
      ..._subscriptions,
      ..._clientSubscriptions.values,
    ]) {
      subscription.cancel();
    }
    _subscriptions.clear();
    _clientSubscriptions.clear();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel();
    super.dispose();
  }
}

/// "Cliente" o "Conductor" (RF-15).
String roleLabel(AccountRole role) =>
    role == AccountRole.client ? 'Cliente' : 'Conductor';

/// El vehículo de [type] en el perfil; sin [type], el que usa.
Vehicle? vehicleOf(ManagedUser? user, String? type) {
  final profile = user?.profile;
  if (profile == null) return null;
  final wanted = type ?? profile.driver.vehicleType;
  return profile.vehicles.where((v) => v.type == wanted).firstOrNull ??
      (wanted == null || wanted == profile.driver.vehicleType
          ? profile.vehicles.firstOrNull
          : null);
}

/// Sin conexión se queda para reintentar (`null`); cualquier otro error (ya
/// se resolvió, cambió la foto…) deja la revisión sin valor y se cierra.
ReviewOutcome? _outcomeOf(
  Result<void> result,
  String title,
  String Function() message,
) => switch (result) {
  Ok() => (ok: true, title: title, message: message()),
  Error(:final error) when error is! NoConnectionException => (
    ok: false,
    title: 'No se aplicó',
    message: '$error',
  ),
  Error() => null,
};

const ReviewOutcome _gone = (
  ok: false,
  title: 'Ya no está pendiente',
  message: 'Otro administrador la resolvió o la cuenta la cambió.',
);

const ReviewOutcome _vehicleChanged = (
  ok: false,
  title: 'El vehículo cambió',
  message:
      'El conductor cambió la foto o el modelo. Ábrelo de nuevo para '
      'revisarlo.',
);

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
    approve = Command0(() {
      final seen = status.accountRole;
      IdentityApproval? approval;
      return _decide(
        () async {
          final result = await identity.approve(
            driverId: driverId,
            submissionId: _review!.submission!.id,
            seenRole: seen,
          );
          if (result case Ok(:final value)) {
            approval = value;
            if (value.registrationPending) await _waitRegistration();
          }
          return result;
        },
        'Identidad aprobada',
        () => _approvedText(approval!, seen),
      );
    })..addListener(_notify);
    reject = Command0(
      () => _decide(
        () => identity.reject(
          driverId: driverId,
          submissionId: _review!.submission!.id,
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

  /// RF-25: rol cambiado, cliente, aprobado o sin registro.
  String _approvedText(IdentityApproval approval, AccountRole seen) => [
    if (approval.roleChanged(seen))
      'Cambió a ${roleLabel(approval.role)} mientras revisabas. Se avisó '
          'como ${roleLabel(approval.role)}.',
    if (approval.registrationPending)
      'Falta decidir su registro de conductor.'
    else if (approval.role == AccountRole.client)
      'Ya puede pedir viajes.'
    else if (approval.activated)
      '$_name quedó activado.'
    else
      'Identidad validada. Aún no ha enviado su registro de conductor.',
  ].join(' ');

  bool _opensRegistration = false;

  /// Tras aprobar la identidad sigue su registro: la tarjeta y el vehículo se
  /// deciden aparte (respuesta 34).
  bool get opensRegistration => _opensRegistration;

  /// La función responde antes de que llegue el cambio en vivo: abrir ya la
  /// revisión del registro la daría por resuelta. Si no llega, queda en la
  /// lista.
  Future<void> _waitRegistration() async {
    if (!_registrationArrived) {
      final arrived = _arrived = Completer<void>();
      await arrived.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
    }
    _opensRegistration = _registrationArrived;
  }

  Completer<void>? _arrived;

  bool get _registrationArrived =>
      IdentityReview.registrationOf(driverId, status) != null;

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

  /// Lo que queda por decidir después (`registroPorDecidir` de
  /// `functions/registro_conductor.js`): "Ser conductor" enviado con placa y
  /// sin activar, en modo conductor o, si trajo tarjeta, también en cliente. No basta
  /// `registro.pendiente`: solo lo pone si ya tenía la identidad validada.
  /// Un rechazo o "Quitar conductor" ponen `solicitudConductor` en false.
  /// Entonces, tras la identidad, sigue su registro (RF-16, RF-32).
  bool get showsRegistration {
    final profile = _driver?.profile;
    return _review != null &&
        (status.accountRole == AccountRole.driver ||
            status.registration?.hasCard == true) &&
        !status.isActivated &&
        _driver?.activationRequested == true &&
        ((profile!.driver.plate ?? '').trim().isNotEmpty ||
            profile.vehicles.any((v) => v.plate.trim().isNotEmpty));
  }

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
    _ when _review?.submission?.referencePath == null =>
      _review?.submission?.proposedPhotoUrl,
    Ok(:final value) => value.proposed ?? _review?.submission?.proposedPhotoUrl,
    Error() => _review?.submission?.proposedPhotoUrl,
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
    if (_registrationArrived && _arrived?.isCompleted == false) {
      _arrived!.complete();
    }
    final seen = _review;
    final now = IdentityReview.of(driverId, status);
    if (seen != null &&
        now?.submission?.id != seen.submission?.id &&
        !_deciding &&
        _outcome == null) {
      // RF-24: otro administrador decidió, o el conductor cambió su foto.
      _outcome = _gone;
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
      _review != null &&
      _byPhotos != null &&
      // Con registro, los datos se deciden en su revisión.
      (_byPhotos! || !showsRegistration) &&
      _reason.trim().isNotEmpty;

  /// Rechazar por las fotos gasta su último intento (RF-21).
  bool get blocksDriver =>
      _byPhotos == true && (_review?.status.attemptsLeft ?? 0) <= 1;

  // ── Decidir ───────────────────────────────────────────────────────────

  bool _deciding = false;
  ReviewOutcome? _outcome;

  /// Al tenerlo, la revisión se cierra.
  ReviewOutcome? get outcome => _outcome;

  Future<Result<void>> _decide(
    Future<Result<void>> Function() run,
    String title,
    String Function() message,
  ) async {
    _deciding = true;
    final result = await run();
    _deciding = false;
    _outcome = _outcomeOf(result, title, message);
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

/// Revisar un registro de conductor sin fotos ([cardType] `null`) o una
/// tarjeta de propiedad suelta: la tarjeta junto al vehículo y el
/// conductor, y decidir (RF-33, RF-39 a RF-41).
class AdminVehicleReviewViewModel extends ChangeNotifier {
  AdminVehicleReviewViewModel({
    required this.driverId,
    this.cardType,
    required IdentityRepository identity,
    required ManagedUserRepository users,
    required DriverStatusRepository statuses,
  }) : _users = users,
       _statuses = statuses {
    cardPhotos = Command0(() => identity.cardPhotoUrls(_review!.card!))
      ..addListener(_notify);
    approve = Command0(() {
      final card = this.card;
      if (isRegistration) {
        // Solo la tarjeta que se vio (D-19).
        final seen = card != null && cardPhotos.completed
            ? card.submissionId
            : null;
        return _decide(
          () => identity.approveRegistration(
            driverId,
            cardSeen: seen,
            vehicleSeen: vehicle,
          ),
          'Registro aprobado',
          () => [
            '$_name quedó activado.',
            if (card == null)
              'Sin tarjeta de propiedad: la enviará después.'
            else if (seen == null && card.state != CardState.approved)
              'La tarjeta de propiedad queda por revisar.',
          ].join(' '),
        );
      }
      // La tarjeta suelta solo se aprueba vista (como D-19).
      if (!canApprove) {
        return Future.value(
          const Result<void>.error(
            AppException('Espera a que carguen las fotos de la tarjeta.'),
          ),
        );
      }
      return _decide(
        () => identity.approveCard(
          vehicleSeen: vehicle,
          uid: driverId,
          type: cardType!,
          submissionId: card!.submissionId ?? '',
        ),
        'Tarjeta aprobada',
        () => 'Le avisamos a $_name.',
      );
    })..addListener(_notify);
    reject = Command1((String reason) async {
      final text = reason.trim();
      if (text.isEmpty) {
        return const Result<void>.error(AppException('Escribe el motivo.'));
      }
      final part = rejectedPart;
      if (part == null) {
        return const Result<void>.error(AppException('Elige qué no coincide.'));
      }
      return _decide(
        () => isRegistration
            ? identity.rejectRegistration(
                driverId,
                reason: text,
                part: part,
                vehicleSeen: vehicle,
              )
            : identity.rejectCard(
                vehicleSeen: vehicle,
                uid: driverId,
                type: cardType!,
                submissionId: card!.submissionId ?? '',
                reason: text,
                part: part,
              ),
        isRegistration ? 'Registro rechazado' : 'Tarjeta rechazada',
        () => 'Le avisamos a $_name el motivo.',
      );
    })..addListener(_notify);
    _listenAll();
  }

  final String driverId;
  final ManagedUserRepository _users;
  final DriverStatusRepository _statuses;

  /// `carro` o `moto`; `null` = el registro.
  final String? cardType;

  final _subscriptions = <StreamSubscription<void>>[];
  bool _disposed = false;

  late final Command0<CardPhotoUrls> cardPhotos;
  late final Command0<void> approve;

  /// Qué falla, la tarjeta o el vehículo; se elige antes de [reject].
  RejectedPart? rejectedPart;

  /// Con el motivo; vacío no envía (RF-25).
  late final Command1<void, String> reject;

  ManagedUser? _driver;
  bool _driverLoaded = false;
  DriverStatus? _status;
  IdentityReview? _review;
  bool _failed = false;
  bool _deciding = false;
  ReviewOutcome? _outcome;

  bool get isRegistration => cardType == null;
  ManagedUser? get driver => _driver;
  DriverStatus get status => _status ?? DriverStatus.empty;
  bool get failed => _failed;
  bool get isLoading => !_failed && (!_driverLoaded || _status == null);

  /// Al tenerlo, la revisión se cierra.
  ReviewOutcome? get outcome => _outcome;

  /// La tarjeta que se muestra; `null` en un registro sin tarjeta.
  VehicleCard? get card => _review?.card;

  DateTime? get submittedAt => _review?.submittedAt;

  CardPhotoUrls? get cardUrls => switch (cardPhotos.result) {
    Ok(:final value) => value,
    _ => null,
  };

  Vehicle? get vehicle =>
      vehicleOf(_driver, cardType ?? status.registration?.cardType);

  /// El registro se aprueba aunque no carguen las fotos (la tarjeta queda
  /// por revisar); la tarjeta suelta, solo con sus fotos.
  bool get canApprove => isRegistration || cardUrls != null;

  String get _name => _driver?.name ?? 'El conductor';

  IdentityReview? _find(DriverStatus status) => isRegistration
      ? IdentityReview.registrationOf(driverId, status)
      : switch (status.cards[cardType]) {
          final card? when card.isLoose => IdentityReview(
            driverId: driverId,
            card: card,
            status: status,
          ),
          _ => null,
        };

  static String _keyOf(IdentityReview r) =>
      '${r.submittedAt}|${r.card?.submissionId}';

  /// Foto y modelo con los que se abrió la revisión.
  (String, String)? _seenVehicle;

  /// El conductor cambió la foto o el modelo mientras se miraba: lo que se vio
  /// ya no es lo que se aprobaría.
  void _checkVehicle() {
    if (_deciding || _outcome != null || isLoading) return;
    final now = (
      vehicle?.photoUrl.trim() ?? '',
      vehicle?.model.trim().toLowerCase() ?? '',
    );
    if ((_seenVehicle ??= now) != now) _outcome = _vehicleChanged;
  }

  void _onStatus(DriverStatus status) {
    _status = status;
    if (!_deciding && _outcome == null) {
      final now = _find(status);
      final seen = _review;
      if (now == null || (seen != null && _keyOf(now) != _keyOf(seen))) {
        // RF-24: otro administrador decidió, o la cuenta la cambió.
        _outcome = _gone;
      } else if (seen == null) {
        _review = now;
        if (now.card != null) unawaited(cardPhotos.execute());
      }
      _checkVehicle();
    }
    _notify();
  }

  void _listenAll() => _subscriptions.addAll([
    _users.watch(driverId).listen((value) {
      _driver = value;
      _driverLoaded = true;
      _checkVehicle();
      _notify();
    }, onError: _onError),
    _statuses.watch(driverId).listen(_onStatus, onError: _onError),
  ]);

  void _onError(Object e, StackTrace st) {
    ErrorReporter.report(e, st, reason: 'revisión de vehículo');
    _failed = true;
    _notify();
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

  Future<Result<void>> _decide(
    Future<Result<void>> Function() run,
    String title,
    String Function() message,
  ) async {
    _deciding = true;
    final result = await run();
    _deciding = false;
    _outcome = _outcomeOf(result, title, message);
    _notify();
    return result;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel();
    for (final c in [cardPhotos, approve, reject]) {
      c.removeListener(_notify);
    }
    super.dispose();
  }
}
