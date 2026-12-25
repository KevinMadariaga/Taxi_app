import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/services/face_detection_service.dart';
import 'package:taxi_app/core/services/image_cropper_service.dart';
import 'package:taxi_app/core/services/image_processing_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/use_cases/update_profile_use_case.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Lo escrito en el formulario.
/// [payments] solo en el conductor.
typedef ProfileForm = ({
  String firstName,
  String lastName,
  String phone,
  PaymentAccounts? payments,
});

// ponytail: ImagePicker, recorte, compresión y ML Kit siguen en core/services
// (legacy); pasan a data/services al migrar "fotos".
class EditProfileViewModel extends ChangeNotifier {
  EditProfileViewModel({
    required this.userId,
    required this.profile,
    required this.isDriver,
    required UpdateProfileUseCase updateProfile,
    required DriverStatusRepository status,
    required TripRequestRepository requests,
  }) : _updateProfile = updateProfile {
    save = Command1(_save)..addListener(_notify);
    // También en modo cliente: quien ya fue conductor validado pierde la
    // validación si cambia la foto (RF-31). Sin documento llega vacío.
    _statusSub = status.watch(userId).listen((value) {
      _status = value;
      _notify();
    }, onError: (Object _) {});
    _programSub = status.watchProgram().listen((value) {
      _program = value;
      _notify();
    }, onError: (Object _) {});
    // El viaje del cliente no está en el estado del conductor (004 RF-24).
    // Solo con conductor: una búsqueda abierta o un programado no bloquean.
    // Sin red no se bloquea: el servidor no lo impide y no hay cómo saberlo.
    if (!isDriver) {
      unawaited(
        requests.findActive(userId, onTripOnly: true).then((result) {
          _clientOnTrip = result is Ok<String?> && result.value != null;
          _notify();
        }),
      );
    }
  }

  bool _clientOnTrip = false;

  final String userId;
  final AccountProfile profile;

  /// Solo el conductor registra dónde le pagan.
  final bool isDriver;
  final UpdateProfileUseCase _updateProfile;

  late final Command1<void, ProfileForm> save;

  final _picker = ImagePicker();
  final _cropper = const ImageCropperService();
  final _processing = const ImageProcessingService();
  // Perezoso: ML Kit solo se crea si se elige una foto.
  FaceDetectionService? _faces;

  /// Foto nueva, aún sin guardar.
  File? _photo;
  File? get photo => _photo;

  StreamSubscription<DriverStatus>? _statusSub;
  DriverStatus? _status;
  StreamSubscription<CommissionProgram>? _programSub;
  CommissionProgram _program = CommissionProgram.none;

  /// Desde la entrada en vigor (o su fecha del grupo de prueba) cambiar la
  /// foto lo deja sin recibir; antes, solo sin aceptar (002 RF-25, RF-47).
  bool get commissionMode =>
      _program.activeFor(_status ?? DriverStatus.empty, DateTime.now());

  /// Por qué no puede cambiar la foto ahora (RF-29, RF-30); `null` si puede.
  String? get photoLockReason {
    if (_clientOnTrip) {
      return 'No puedes cambiar tu foto durante un viaje. Podrás hacerlo '
          'cuando termine.';
    }
    final status = _status;
    if (status == null) return null;
    if (_onTrip(status.activeTrip)) {
      return 'No puedes cambiar tu foto durante una carrera. Podrás hacerlo '
          'cuando termine.';
    }
    if (status.identity == IdentityState.inReview) {
      return 'No puedes cambiar tu foto mientras revisamos tu identidad.';
    }
    return null;
  }

  // `carreraActiva` sigue hasta que el servidor cobra. Con un fallo de cobro
  // o en revisión de 72 h la carrera ya terminó: no bloquea.
  static bool _onTrip(ActiveTrip? trip) =>
      trip != null && trip.failures == 0 && !trip.underReview;

  /// Validado: cambiar la foto lo deja sin recibir (en la fase previa, sin
  /// aceptar) hasta que un administrador la apruebe; se avisa antes (RF-25).
  bool get photoNeedsApproval => _status?.identity == IdentityState.verified;

  /// Guardó una foto nueva estando validado: toca validar ya (RF-26).
  bool _mustValidate = false;
  bool get mustValidate => _mustValidate;

  bool _checkingFace = false;
  bool get checkingFace => _checkingFace;
  bool get busy => save.running || _checkingFace;

  ProfileForm get initialForm => (
    firstName: profile.firstName,
    lastName: profile.lastName,
    phone: profile.phone,
    payments: isDriver ? profile.payments : null,
  );

  bool hasChanges(ProfileForm form) {
    final old = initialForm;
    return _photo != null ||
        form.firstName.trim() != old.firstName ||
        form.lastName.trim() != old.lastName ||
        form.phone.trim() != old.phone ||
        !_samePayments(form.payments, old.payments);
  }

  static bool _samePayments(PaymentAccounts? a, PaymentAccounts? b) {
    if (a == null || b == null) return a == b;
    final (x, y) = (a.toMap(), b.toMap());
    return x.keys.every((k) => x[k] == y[k]);
  }

  Future<Result<void>> _save(ProfileForm form) async {
    final needsApproval = _photo != null && photoNeedsApproval;
    final result = await _updateProfile(
      userId,
      ProfileChanges(
        firstName: form.firstName,
        lastName: form.lastName,
        phone: form.phone,
        photo: _photo,
        payments: form.payments,
      ),
    );
    if (result is Ok) _mustValidate = needsApproval;
    return result;
  }

  /// Toma o elige la foto, la recorta y la comprime. Devuelve el mensaje para
  /// mostrar si no sirvió; `null` si quedó lista o la persona canceló.
  ///
  /// [confirmFlip] corrige el espejado de la cámara frontal.
  Future<String?> pickPhoto(
    ImageSource source, {
    required Future<File?> Function(File photo) confirmFlip,
  }) async {
    if (photoLockReason case final reason?) return reason;
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1200,
      );
      if (picked == null) return null;
      var file = File(picked.path);

      // Antes del recorte, para no hacer recortar una foto que igual se va a
      // rechazar.
      if (!await _hasFace(file.path)) {
        return 'No se ve un rostro claro. Mira a la cámara con buena luz e '
            'inténtalo de nuevo.';
      }
      if (source == ImageSource.camera) {
        final flipped = await confirmFlip(file);
        if (flipped == null) return null;
        file = flipped;
      }

      final cropped = await _cropper.cropProfileImage(sourcePath: file.path);
      if (cropped == null) return null;

      final ready = await _processing.compressProfilePhoto(cropped);
      if (await ready.length() > ImageProcessingService.rejectBytes) {
        return 'La foto pesa demasiado. Intenta con otra.';
      }
      _photo = ready;
      _notify();
      return null;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'edit_profile_view_model');
      return 'No se pudo obtener la foto. Revisa los permisos de la app e '
          'intenta de nuevo.';
    }
  }

  Future<bool> _hasFace(String path) async {
    _checkingFace = true;
    _notify();
    try {
      return await (_faces ??= FaceDetectionService()).hasFace(path);
    } finally {
      _checkingFace = false;
      _notify();
    }
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    save.removeListener(_notify);
    _statusSub?.cancel();
    _programSub?.cancel();
    _faces?.dispose();
    super.dispose();
  }
}
