import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/notification_settings/notification_settings_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/core/vehicle_form.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Un cliente registra su vehículo para ser conductor.
class DriverRegistrationViewModel extends ChangeNotifier {
  DriverRegistrationViewModel({
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
    required LocationRepository location,
    required NotificationSettingsRepository notifications,
    required DriverStatusRepository driverStatus,
  }) : _auth = auth,
       _users = users,
       _session = session,
       _location = location,
       _notifications = notifications {
    load = Command0(_load)..addListener(_notify);
    submit = Command1(_submit)..addListener(_notify);
    load.execute();
    final uid = auth.currentUserId;
    if (uid != null) {
      _statusSub = driverStatus.watch(uid).listen(
        (status) {
          _status = status;
          _statusLoaded = true;
          _notify();
        },
        onError: (Object e, StackTrace st) =>
            ErrorReporter.report(e, st, reason: 'registro: estado'),
      );
    }
  }

  StreamSubscription<DriverStatus>? _statusSub;
  DriverStatus _status = DriverStatus.empty;

  /// Sin saber su estado no se le dice que se valide: puede estarlo ya. El
  /// inicio del conductor se lo pide si le falta.
  bool _statusLoaded = false;

  /// RF-32: ya validado, no se le vuelven a pedir las fotos de su cara.
  bool get asksIdentity =>
      _statusLoaded && _status.identity != IdentityState.verified;

  bool get identityVerified => _status.identity == IdentityState.verified;

  /// Al enviar el registro siguen las 3 fotos de su cara: sin validar o por
  /// corregir. En revisión, validada o bloqueada no hay nada que enviar.
  bool get needsFacePhotos =>
      _statusLoaded &&
      switch (_status.identity) {
        IdentityState.unverified || IdentityState.rejected => true,
        _ => false,
      };

  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;
  final LocationRepository _location;
  final NotificationSettingsRepository _notifications;

  /// Lo que ya hubiera registrado. Si falla, el formulario sigue vacío y se
  /// puede llenar igual.
  late final Command0<VehicleForm> load;
  late final Command1<void, VehicleForm> submit;

  VehicleType _type = VehicleType.carro;
  VehicleType get type => _type;

  VehicleType? _registeredType;
  String _registeredPhoto = '';

  /// La foto ya guardada, solo si es de este tipo de vehículo.
  String get photoUrl => _type == _registeredType ? _registeredPhoto : '';

  File? _photo;
  File? get photo => _photo;

  VehicleErrors _errors = noVehicleErrors;
  VehicleErrors get errors => _errors;

  String _plate = '';

  /// La placa escrita: decide si sirve la tarjeta ya enviada.
  void setPlate(String plate) {
    if (plate == _plate) return;
    _plate = plate;
    _notify();
  }

  CardPhotos? _card;

  /// Frente y reverso tomados en esta pantalla.
  CardPhotos? get card => _card;

  void setCard(CardPhotos card) {
    _card = card;
    _cardError = null;
    _notify();
  }

  /// La de un `tarjetaEnviar` que respondió `tarjeta_cambiada`.
  String? _staleSubmissionId;

  /// Respuesta 25: una suelta o aprobada de este tipo con la misma placa se
  /// reutiliza sin fotos nuevas. Otro tipo u otra placa piden fotos.
  VehicleCard? get reusableCard {
    final card = _status.cards[_type.firestoreKey];
    if (card == null ||
        card.submissionId == null ||
        card.submissionId == _staleSubmissionId ||
        !(card.isLoose || card.state == CardState.approved) ||
        _normalize(card.plate) != _normalize(_plate)) {
      return null;
    }
    return card;
  }

  static String _normalize(String plate) =>
      plate.replaceAll(RegExp(r'\s+'), '').toUpperCase();

  String? _cardError;
  String? get cardError => _cardError;

  void select(VehicleType type) {
    // Las fotos son de la tarjeta del otro vehículo.
    if (type != _type) _card = null;
    _type = type;
    clearErrors();
  }

  void clearErrors() {
    _errors = noVehicleErrors;
    _cardError = null;
    _notify();
  }

  bool validate(VehicleForm form) {
    _errors = validateVehicle(
      form,
      type: _type,
      hasPhoto: _photo != null || photoUrl.isNotEmpty,
    );
    _cardError = _card == null && reusableCard == null
        ? 'Toma las dos fotos de la tarjeta de propiedad.'
        : null;
    _notify();
    return _errors == noVehicleErrors && _cardError == null;
  }

  /// Devuelve el mensaje para mostrar si la foto no sirvió.
  Future<String?> pickPhoto(ImageSource source) async {
    final (:photo, :problem) = await pickVehiclePhoto(source);
    if (photo != null) {
      _photo = photo;
      clearErrors();
    }
    return problem;
  }

  Future<Result<VehicleForm>> _load() async {
    final uid = _auth.currentUserId;
    if (uid == null) return const Result.error(AppException('Sin sesión.'));
    switch (await _users.getAccount(uid)) {
      case Error(:final error):
        return Result.error(error);
      case Ok(:final value):
        unawaited(_users.markDriverRegistrationStarted(uid));
        final driver = value.driver;
        _registeredPhoto = driver.vehiclePhotoUrl ?? '';
        _registeredType = driver.isMoto ? VehicleType.moto : VehicleType.carro;
        if (_photo == null) _type = _registeredType!;
        return Result.ok((
          plate: driver.plate ?? '',
          model: driver.vehicleModel,
          color: driver.vehicleColor,
        ));
    }
  }

  Future<Result<void>> _submit(VehicleForm form) async {
    final uid = _auth.currentUserId;
    if (uid == null) return const Result.error(AppException('Sin sesión.'));
    final reuse = _card == null ? reusableCard?.submissionId : null;
    final result = await _users.registerDriver(
      uid,
      VehicleChanges(
        type: _type.firestoreKey,
        plate: form.plate,
        model: form.model,
        color: form.color,
        photo: _photo,
        photoUrl: photoUrl,
      ),
      card: _card,
      cardSubmissionId: reuse,
    );
    if (result case Error(error: CardChangedException())) {
      _staleSubmissionId = reuse;
    }
    if (result is Ok) {
      // Para que al reabrir la app entre como conductor.
      await _session.remember(role: UserRole.driver);
      // Ubicación en segundo plano no: se pide al aceptar el primer viaje.
      await _notifications.requestPermission();
      await _location.requestPermission();
    }
    return result;
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_statusSub?.cancel());
    load.removeListener(_notify);
    submit.removeListener(_notify);
    super.dispose();
  }
}
