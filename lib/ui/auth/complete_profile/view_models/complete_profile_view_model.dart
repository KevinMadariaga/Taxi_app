import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/services/face_detection_service.dart';
import 'package:taxi_app/core/services/image_cropper_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/use_cases/complete_profile_use_case.dart';
import 'package:taxi_app/ui/auth/complete_profile/view_models/profile_form_validator.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Lo que se envía al tocar "Crear mi cuenta".
typedef ProfileSubmission = ({
  String firstName,
  String lastName,
  String phone,
  String? email,
});

/// Registro del cliente en tres pasos: nombre y apellido → celular → foto.
///
/// No recibe `BuildContext`: los diálogos (cámara o galería, voltear la
/// foto) los abre la vista y le pasa el resultado.
// ponytail: ImagePicker, ImageCropperService y FaceDetectionService siguen
// en core/services (legacy); pasan a data/services al migrar "fotos".
class CompleteProfileViewModel extends ChangeNotifier {
  CompleteProfileViewModel({
    required this.uid,
    required UserRepository users,
    required CompleteProfileUseCase completeProfile,
    ImageCropperService? imageCropperService,
    ImagePicker? imagePicker,
    FaceDetectionService? faceDetectionService,
  }) : _users = users,
       _completeProfile = completeProfile,
       _injectedFaceDetection = faceDetectionService,
       _imageCropperService =
           imageCropperService ?? const ImageCropperService(),
       _imagePicker = imagePicker ?? ImagePicker() {
    load = Command0<void>(_load)..addListener(_safeNotify);
    save = Command1<void, ProfileSubmission>(_save)..addListener(_safeNotify);
  }

  final String uid;
  final UserRepository _users;
  final CompleteProfileUseCase _completeProfile;
  final ImageCropperService _imageCropperService;
  final ImagePicker _imagePicker;

  /// Carga el perfil guardado (datos y foto de un intento anterior).
  late final Command0<void> load;

  /// Valida todo, sube la foto y completa el registro.
  late final Command1<void, ProfileSubmission> save;

  // Perezoso: el detector de ML Kit solo se crea si el usuario elige una
  // foto, no al abrir la pantalla.
  final FaceDetectionService? _injectedFaceDetection;
  FaceDetectionService? _faceDetection;
  FaceDetectionService get _detector =>
      _faceDetection ??= _injectedFaceDetection ?? FaceDetectionService();

  bool _validatingFace = false;
  bool get validatingFace => _validatingFace;

  AppUser? _currentUser;
  XFile? _selectedImage;
  String? _errorMessage;

  AppUser? get currentUser => _currentUser;
  XFile? get selectedImage => _selectedImage;
  bool get saving => save.running;
  String? get errorMessage => _errorMessage;

  /// Errores del último formulario validado. Un campo solo muestra el suyo
  /// cuando el usuario ya pasó por él (salió del campo) o intentó enviar:
  /// no se pinta todo en rojo apenas se abre la pantalla.
  Map<ProfileField, FieldError> _errors = const {};
  final Set<ProfileField> _visible = {};
  int _failedAttempts = 0;

  String? errorFor(ProfileField field) =>
      _visible.contains(field) ? _errors[field]?.message : null;

  /// Hay algún error de campo a la vista (el banner es solo para lo demás).
  bool get hasFieldErrors =>
      ProfileField.values.any((f) => errorFor(f) != null);

  /// Cambia en cada envío rechazado: la vista lo usa para sacudir los
  /// campos con error aunque sean los mismos que la vez anterior.
  int get failedAttempts => _failedAttempts;

  bool get hasPhoto => _selectedImage != null || hasPreviousPhoto;

  /// `true` si el usuario ya tiene una foto guardada en `usuarios/{uid}.foto`
  /// de un intento anterior de completar el perfil, en cuyo caso no hace
  /// falta tomar una nueva. Nunca viene del proveedor: ni Google ni Apple
  /// entregan foto en el alta, así que en una cuenta nueva siempre es `false`.
  bool get hasPreviousPhoto => (_currentUser?.photoUrl ?? '').trim().isNotEmpty;

  /// Pasos del registro y los campos que valida cada uno, en orden.
  static const List<List<ProfileField>> steps = [
    [ProfileField.firstName, ProfileField.lastName],
    [ProfileField.phone],
    [ProfileField.photo],
  ];

  int _step = 0;
  int get step => _step;
  bool get isLastStep => _step == steps.length - 1;

  static int _stepOf(ProfileField field) =>
      steps.indexWhere((fields) => fields.contains(field));

  /// Valida solo los campos del paso actual. Si están bien pasa al
  /// siguiente y devuelve `null`; si no, deja sus errores a la vista y
  /// devuelve el primer campo a corregir.
  ProfileField? advance(ProfileForm f) {
    final errors = validateClientProfile(f);
    final pending = steps[_step].where(errors.containsKey);
    if (pending.isNotEmpty) {
      _errors = errors;
      _visible.addAll(steps[_step]);
      _failedAttempts++;
      _safeNotify();
      return pending.first;
    }
    if (!isLastStep) {
      _step++;
      _safeNotify();
    }
    return null;
  }

  /// Vuelve al paso anterior; `false` si ya está en el primero.
  bool goBack() {
    if (_step == 0 || saving) return false;
    _step--;
    _errorMessage = null;
    _safeNotify();
    return true;
  }

  /// Campos que ya están bien (check verde de cada campo).
  Set<ProfileField> validFields(ProfileForm f) {
    final errors = validateClientProfile(f);
    return ProfileField.values.where((c) => !errors.containsKey(c)).toSet();
  }

  /// El usuario salió de [field]: a partir de acá se le muestra su error.
  void markVisited(ProfileField field, ProfileForm f) {
    _visible.add(field);
    revalidate(f);
  }

  /// Revalida en vivo (al escribir) solo si ya hay algún error a la vista,
  /// para que el mensaje desaparezca apenas se corrige.
  void revalidate(ProfileForm f) {
    if (_errorMessage != null) {
      _errorMessage = null;
      _safeNotify();
    }
    if (_visible.isEmpty) return;
    _errors = validateClientProfile(f);
    _safeNotify();
  }

  Future<Result<void>> _load() async {
    _errorMessage = null;
    final result = await _users.getUser(uid);
    switch (result) {
      case Ok(:final value):
        _currentUser = value;
      case Error():
        _errorMessage = 'No fue posible cargar la información inicial.';
    }
    return result;
  }

  /// Toma o elige la foto desde [source], valida que se vea un rostro y la
  /// recorta. [confirmFlip] (solo cámara) muestra la vista previa para
  /// voltear el espejado de la cámara frontal; `null` = el usuario canceló.
  ///
  /// Nunca lanza: un `PlatformException` (permiso denegado, equipo sin
  /// cámara, fallo del cropper) dejaba al usuario tocando el avatar sin que
  /// pasara nada, atrapado en "Completa tu perfil".
  Future<void> pickPhoto(
    ImageSource source, {
    required Future<File?> Function(File photo) confirmFlip,
  }) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 100,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (picked == null) return;

      var sourceFile = File(picked.path);

      // Antes del flip/crop, para no hacer recortar una foto que igual se
      // va a rechazar.
      if (!await _hasFace(sourceFile.path)) return;

      // El "voltear" corrige el espejado que aplica la cámara frontal — no
      // aplica a una foto ya elegida de galería.
      if (source == ImageSource.camera) {
        final flipped = await confirmFlip(sourceFile);
        if (flipped == null) return;
        sourceFile = flipped;
      }

      final cropped = await _imageCropperService.cropProfileImage(
        sourcePath: sourceFile.path,
      );
      if (cropped == null) return;

      // Y otra vez sobre el recorte, que es lo que se sube: el usuario pudo
      // haber dejado la cara fuera del cuadro.
      if (!await _hasFace(cropped.path)) return;

      _selectedImage = XFile(cropped.path);
      _errorMessage = null;
      _errors = Map.of(_errors)..remove(ProfileField.photo);
      _safeNotify();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'complete_profile_view_model');
      _errorMessage = hasPreviousPhoto
          ? 'No se pudo obtener la foto. Puedes continuar con tu foto actual.'
          : 'No se pudo obtener la foto. Revisa los permisos de la app e '
                'intenta de nuevo.';
      _safeNotify();
    }
  }

  /// `false` (y deja el error bajo la foto) si no se ve un rostro. Si el
  /// detector falla, `FaceDetectionService.hasFace` deja pasar la foto: un
  /// fallo del modelo no debe dejar al usuario sin poder registrarse.
  Future<bool> _hasFace(String path) async {
    _validatingFace = true;
    _safeNotify();
    try {
      final ok = await _detector.hasFace(path);
      if (!ok) {
        _errors = {
          ..._errors,
          ProfileField.photo: const FieldError(
            'No se ve un rostro en la foto. Usa una foto tuya, de frente '
            'y con buena luz.',
            missing: false,
          ),
        };
        _visible.add(ProfileField.photo);
      }
      return ok;
    } finally {
      _validatingFace = false;
      _safeNotify();
    }
  }

  Future<Result<void>> _save(ProfileSubmission s) async {
    _errorMessage = null;
    var phone = normalizePhone10(s.phone);
    if (phone.isEmpty) phone = normalizePhone10(_currentUser?.phone);

    // Solo se exige foto nueva si tampoco hay una previa guardada (ver
    // `hasPreviousPhoto`): quien ya completó el perfil una vez y vuelve sin
    // poder usar la cámara no queda encerrado.
    final errors = validateClientProfile(
      ProfileForm(
        firstName: s.firstName,
        lastName: s.lastName,
        phone: phone,
        hasPhoto: hasPhoto,
      ),
    );
    if (errors.isNotEmpty) {
      _errors = errors;
      _visible.addAll(ProfileField.values);
      _failedAttempts++;
      // Lleva al paso del primer dato que falta (ej. el teléfono de la
      // cuenta cambió entre pasos).
      _step = _stepOf(ProfileField.values.firstWhere(errors.containsKey));
      return Result.error(AppException(profileSummaryMessage(errors)!));
    }

    // La sesión (rol + perfil completo en caché) la guarda el caso de uso.
    final email = s.email?.trim();
    final result = await _completeProfile(
      CompleteProfileParams(
        uid: uid,
        firstName: s.firstName.trim(),
        lastName: s.lastName.trim(),
        phone: phone,
        photo: _selectedImage != null ? File(_selectedImage!.path) : null,
        email: (email ?? '').isEmpty ? null : email,
      ),
    );

    switch (result) {
      case Ok(:final value):
        _currentUser = value;
        return const Result.ok(null);
      case Error(:final error):
        _errorMessage = error is AppException
            ? error.message
            : 'No se pudo guardar tu perfil. Intenta de nuevo.';
        return Result.error(error);
    }
  }

  // La cámara y el recorte abren UI nativa que puede tardar minutos: si el
  // usuario sale de la pantalla mientras tanto, un notify posterior
  // revienta con "used after being disposed".
  bool _disposed = false;

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // Sin `dispose()` de los Command: si la vista se cierra con uno
    // corriendo, su `notifyListeners` final reventaría sobre un notifier
    // ya destruido. Basta con desconectarlos.
    load.removeListener(_safeNotify);
    save.removeListener(_safeNotify);
    // Solo el que creó el detector; uno inyectado lo cierra su dueño.
    if (_injectedFaceDetection == null) _faceDetection?.dispose();
    super.dispose();
  }
}
