import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/services/face_detection_service.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Versión del texto de la autorización que se muestra (RF-8). Cambia cada
/// vez que cambie ese texto. Toda autorización ya dada, de cualquier versión,
/// vale en modo cliente y conductor (004 RF-12, respuesta 31).
const identityConsentVersion = '2026-12-24';

/// Foto tomada con la cámara: JPEG y cuántas caras se ven (`null` si el
/// detector falló).
typedef FrontPhoto = ({Uint8List bytes, int? faces});

/// Abre la cámara; `null` si la persona cerró la cámara sin tomar la foto.
/// Un error con mensaje para mostrar es un `AppException`.
typedef TakeFrontPhoto = Future<FrontPhoto?> Function();

/// Lo que ve el conductor en "Validar identidad".
enum IdentityStep {
  loading,
  consent,
  profilePhoto,
  capture,
  inReview,
  blocked,
  verified,
}

/// La foto se puede copiar para comparar solo si está en la carpeta del
/// propio conductor en Storage. Igual que `rutaEnStorage` de
/// `functions/identidad.js`: la de Google o Apple no sirve (RF-10).
bool isOwnStoragePhoto(String url, String uid) {
  final match = RegExp(r'/o/([^?#]+)').firstMatch(url);
  if (match == null) return false;
  try {
    final path = Uri.decodeComponent(match.group(1)!);
    return path.startsWith('usuarios/$uid/') && !path.contains('..');
  } on ArgumentError {
    return false;
  }
}

// ponytail: ImagePicker y ML Kit siguen en core/services (legacy), como en
// Editar perfil; pasan a data/services al migrar "fotos".
/// "Validar identidad" (spec 002): autorización, foto de perfil propia, 3
/// fotos con la cámara frontal y el estado de la revisión. El estado lo
/// escribe solo el servidor; las fotos tomadas viven en memoria hasta
/// enviarlas, así que cerrar a mitad no envía nada (CA-24).
class IdentityValidationViewModel extends ChangeNotifier {
  IdentityValidationViewModel({
    required AuthRepository auth,
    required DriverStatusRepository status,
    required IdentityRepository identity,
    required UserRepository users,
    required SessionRepository session,
    TakeFrontPhoto? takePhoto,
  }) : userId = auth.currentUserId,
       _status = status,
       _identity = identity,
       _users = users,
       _session = session,
       _injectedTakePhoto = takePhoto {
    consent = Command0(_consent)..addListener(_notify);
    capture = Command0(_capture)..addListener(_notify);
    submit = Command0(_submit)..addListener(_notify);
    withdraw = Command0(_withdraw)..addListener(_notify);
  }

  final String? userId;
  final DriverStatusRepository _status;
  final IdentityRepository _identity;
  final UserRepository _users;
  final SessionRepository _session;
  final TakeFrontPhoto? _injectedTakePhoto;

  /// El modo de la cuenta en este teléfono; `null` hasta leerlo o si no hay.
  UserRole? _role;
  bool _roleRead = false;

  /// Modo cliente: textos de la 004 (RF-15, RF-25). Sin rol guardado, el que
  /// copió el servidor; sin documento ese dice conductor.
  bool get isClient => switch (_role) {
    UserRole.client => true,
    UserRole.driver => false,
    _ => _driver?.accountRole == AccountRole.client,
  };

  /// Su registro de conductor está aprobado.
  bool get isActivated => _driver?.isActivated ?? false;

  /// Autoriza el uso de las fotos con [identityConsentVersion] (RF-8).
  late final Command0<void> consent;

  /// Toma una foto; si no se ve exactamente una cara, el error dice cómo
  /// repetirla (RF-12).
  late final Command0<void> capture;

  /// Sube las 3 fotos y deja el envío en revisión (RF-13).
  late final Command0<void> submit;

  /// Retira la autorización: el servidor borra las fotos (RF-37).
  late final Command0<void> withdraw;

  StreamSubscription<DriverStatus>? _sub;
  StreamSubscription<CommissionProgram>? _programSub;
  CommissionProgram _program = CommissionProgram.none;
  FaceDetectionService? _faces;
  bool _disposed = false;

  DriverStatus? _driver;
  bool _statusFailed = false;
  AccountProfile? _account;
  bool _accountFailed = false;

  /// Lo que se hizo aquí y el servidor todavía no reflejó.
  bool? _consentOverride;
  bool _justSubmitted = false;

  final _captures = <Uint8List>[];
  List<Uint8List> get captures => List.unmodifiable(_captures);

  IdentityState? get identity => _driver?.identity;

  /// Desde la entrada en vigor (o su fecha del grupo de prueba) sin validar
  /// no recibe; antes solo no acepta. Elige los textos (002 RF-47).
  bool get commissionMode =>
      _program.activeFor(_driver ?? DriverStatus.empty, DateTime.now());

  /// Perfil para "Subir foto de perfil"; `null` mientras carga.
  AccountProfile? get account => _account;

  bool get consented => _consentOverride ?? _driver?.consented ?? false;

  IdentityRejection? get rejection => _driver?.lastRejection;

  int get attemptsLeft => _driver?.attemptsLeft ?? 0;

  /// No se pudo leer el estado o, cuando hace falta, el perfil.
  bool get failed =>
      (_statusFailed && _driver == null) ||
      (_accountFailed && _account == null && _needsAccount);

  bool get _needsAccount => switch (_driver?.identity) {
    IdentityState.unverified || IdentityState.rejected => consented,
    _ => false,
  };

  IdentityStep get step {
    final driver = _driver;
    if (driver == null || !_roleRead) return IdentityStep.loading;
    if (_justSubmitted) return IdentityStep.inReview;
    switch (driver.identity) {
      case IdentityState.verified:
        return IdentityStep.verified;
      case IdentityState.inReview:
        return IdentityStep.inReview;
      case IdentityState.blocked:
        return IdentityStep.blocked;
      case IdentityState.unverified || IdentityState.rejected:
        if (!consented) return IdentityStep.consent;
        final account = _account;
        final uid = userId;
        if (account == null || uid == null) return IdentityStep.loading;
        return isOwnStoragePhoto(account.photoUrl, uid)
            ? IdentityStep.capture
            : IdentityStep.profilePhoto;
    }
  }

  void start() {
    final uid = userId;
    if (uid == null) {
      _statusFailed = true;
      _accountFailed = true;
      return _notify();
    }
    if (!_roleRead) {
      unawaited(
        _session.read().then(
          (cached) {
            _role = cached.role;
            _roleRead = true;
            _notify();
          },
          onError: (Object _) {
            _roleRead = true;
            _notify();
          },
        ),
      );
    }
    _sub = _status
        .watch(uid)
        .listen(
          _onStatus,
          onError: (Object _) {
            _statusFailed = true;
            _notify();
          },
        );
    _programSub ??= _status.watchProgram().listen((program) {
      _program = program;
      _notify();
    }, onError: (Object _) {});
    unawaited(reloadAccount());
  }

  /// Vuelve a leer lo que falló.
  void retry() {
    if (_statusFailed && _driver == null) {
      unawaited(_sub?.cancel());
      _statusFailed = false;
      start();
    } else {
      unawaited(reloadAccount());
    }
  }

  /// Tras subir una foto de perfil nueva.
  Future<void> reloadAccount() async {
    final uid = userId;
    if (uid == null) return;
    _accountFailed = false;
    _notify();
    switch (await _users.getAccount(uid)) {
      case Ok(:final value):
        _account = value;
      case Error():
        _accountFailed = true;
    }
    _notify();
  }

  /// Descarta las fotos tomadas para empezar otra vez.
  void restart() {
    _captures.clear();
    capture.clearResult();
  }

  void _onStatus(DriverStatus driver) {
    _driver = driver;
    _statusFailed = false;
    if (_consentOverride == driver.consented) _consentOverride = null;
    if (driver.identity != IdentityState.unverified &&
        driver.identity != IdentityState.rejected) {
      _justSubmitted = false;
    }
    _notify();
  }

  Future<Result<void>> _consent() async {
    final result = await _identity.consent(identityConsentVersion);
    if (result is Ok) _consentOverride = true;
    return result;
  }

  Future<Result<void>> _capture() async {
    if (step != IdentityStep.capture || _captures.length >= 3) {
      return const Result.ok(null);
    }
    final FrontPhoto? photo;
    try {
      photo = await (_injectedTakePhoto ?? _takeFrontPhoto)();
    } on AppException catch (e) {
      return Result.error(e);
    } catch (_) {
      return const Result.error(AppException(_cameraFailed));
    }
    if (photo == null) return const Result.ok(null);
    final faces = photo.faces;
    if (faces == 0) {
      return const Result.error(
        AppException(
          'No se ve tu cara. Mira de frente a la cámara, con buena luz y sin '
          'gafas oscuras, casco ni tapabocas, y tómala de nuevo.',
        ),
      );
    }
    if (faces != null && faces > 1) {
      return const Result.error(
        AppException(
          'Se ve más de una cara. Tómala de nuevo sin otras personas en la '
          'foto.',
        ),
      );
    }
    _captures.add(photo.bytes);
    return const Result.ok(null);
  }

  Future<Result<void>> _submit() async {
    final uid = userId;
    if (uid == null || step != IdentityStep.capture || _captures.length < 3) {
      return const Result.ok(null);
    }
    final result = await _identity.submit(uid: uid, captures: [..._captures]);
    if (result is Ok) {
      _captures.clear();
      capture.clearResult();
      _justSubmitted = true;
    }
    return result;
  }

  Future<Result<void>> _withdraw() async {
    final result = await _identity.withdraw();
    if (result is Ok) {
      _consentOverride = false;
      _justSubmitted = false;
      restart();
    }
    return result;
  }

  /// Cámara frontal, sin galería (RF-11). Comprimida a JPEG muy por debajo
  /// de los 5 MB de `storage.rules`.
  Future<FrontPhoto?> _takeFrontPhoto() async {
    final XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        imageQuality: 70,
        maxWidth: 1280,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      throw AppException(
        e.code == 'camera_access_denied'
            ? 'Ride no tiene permiso para usar la cámara. Actívalo en los '
                  'ajustes del teléfono e intenta de nuevo.'
            : _cameraFailed,
      );
    }
    if (picked == null) return null;
    final faces = await (_faces ??= FaceDetectionService()).countFaces(
      picked.path,
    );
    return (bytes: await picked.readAsBytes(), faces: faces);
  }

  static const _cameraFailed = 'No se pudo abrir la cámara. Intenta de nuevo.';

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_sub?.cancel());
    unawaited(_programSub?.cancel());
    for (final c in [consent, capture, submit, withdraw]) {
      c.removeListener(_notify);
    }
    unawaited(_faces?.dispose());
    super.dispose();
  }
}
