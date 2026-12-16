import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/services/face_detection_service.dart';
import 'package:taxi_app/core/services/image_cropper_service.dart';
import 'package:taxi_app/core/services/image_processing_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/use_cases/update_profile_use_case.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Lo escrito en el formulario.
typedef ProfileForm = ({String firstName, String lastName, String phone});

// ponytail: ImagePicker, recorte, compresión y ML Kit siguen en core/services
// (legacy); pasan a data/services al migrar "fotos".
class EditProfileViewModel extends ChangeNotifier {
  EditProfileViewModel({
    required this.userId,
    required this.profile,
    required UpdateProfileUseCase updateProfile,
  }) : _updateProfile = updateProfile {
    save = Command1(_save)..addListener(_notify);
  }

  final String userId;
  final AccountProfile profile;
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

  bool _checkingFace = false;
  bool get checkingFace => _checkingFace;
  bool get busy => save.running || _checkingFace;

  ProfileForm get initialForm => (
    firstName: profile.firstName,
    lastName: profile.lastName,
    phone: profile.phone,
  );

  bool hasChanges(ProfileForm form) {
    final old = initialForm;
    return _photo != null ||
        form.firstName.trim() != old.firstName ||
        form.lastName.trim() != old.lastName ||
        form.phone.trim() != old.phone;
  }

  Future<Result<void>> _save(ProfileForm form) => _updateProfile(
    userId,
    ProfileChanges(
      firstName: form.firstName,
      lastName: form.lastName,
      phone: form.phone,
      photo: _photo,
    ),
  );

  /// Toma o elige la foto, la recorta y la comprime. Devuelve el mensaje para
  /// mostrar si no sirvió; `null` si quedó lista o la persona canceló.
  ///
  /// [confirmFlip] corrige el espejado de la cámara frontal.
  Future<String?> pickPhoto(
    ImageSource source, {
    required Future<File?> Function(File photo) confirmFlip,
  }) async {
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
      if (await ready.length() > ImageProcessingService.profile.maxBytes) {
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
    _faces?.dispose();
    super.dispose();
  }
}
