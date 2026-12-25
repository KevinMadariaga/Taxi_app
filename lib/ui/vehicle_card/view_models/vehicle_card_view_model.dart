import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Una foto de la cámara; `null` si la persona la cerró sin tomarla.
typedef TakeCardPhoto = Future<Uint8List?> Function();

enum CardSide { front, back }

/// Fotos de la tarjeta de propiedad (004 RF-39): frente y reverso, solo con
/// la cámara trasera. Con [submits] la envía sola (RF-41); si no, la pantalla
/// devuelve [photos] a quien la abrió ("Ser conductor", "Mis vehículos").
class VehicleCardViewModel extends ChangeNotifier {
  VehicleCardViewModel({
    required this.type,
    required AuthRepository auth,
    required UserRepository users,
    this.submits = false,
    TakeCardPhoto? takePhoto,
  }) : _auth = auth,
       _users = users,
       _takePhoto = takePhoto ?? _takeRearPhoto {
    capture = Command0(_capture)..addListener(_notify);
    submit = Command0(_submit)..addListener(_notify);
  }

  /// `carro` o `moto`.
  final String type;
  final bool submits;
  final AuthRepository _auth;
  final UserRepository _users;
  final TakeCardPhoto _takePhoto;

  /// Abre la cámara; también es "Repetir": reemplaza la foto del lado.
  late final Command0<void> capture;
  late final Command0<void> submit;

  CardSide _side = CardSide.front;
  CardSide get side => _side;

  Uint8List? _front;
  Uint8List? _back;

  /// La foto del lado actual, por confirmar.
  Uint8List? get preview => _side == CardSide.front ? _front : _back;

  CardPhotos? _photos;

  /// Las dos fotos, después de "Usar foto" en el reverso.
  CardPhotos? get photos => _photos;

  void usePhoto() {
    if (preview == null) return;
    if (_side == CardSide.front) {
      _side = CardSide.back;
    } else {
      _photos = CardPhotos(front: _front!, back: _back!);
    }
    _notify();
  }

  Future<Result<void>> _capture() async {
    final Uint8List? bytes;
    try {
      bytes = await _takePhoto();
    } on AppException catch (e) {
      return Result.error(e);
    }
    if (bytes != null) {
      if (_side == CardSide.front) {
        _front = bytes;
      } else {
        _back = bytes;
      }
    }
    return const Result.ok(null);
  }

  Future<Result<void>> _submit() async {
    final uid = _auth.currentUserId;
    final card = _photos;
    if (uid == null || card == null) return const Result.ok(null);
    return _users.submitCard(uid, type, card);
  }

  /// Comprimida a JPEG muy por debajo de los 5 MB de `storage.rules`.
  static Future<Uint8List?> _takeRearPhoto() async {
    final XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        imageQuality: 75,
        maxWidth: 1600,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      throw AppException(
        e.code == 'camera_access_denied'
            ? 'Ride no tiene permiso para usar la cámara. Actívalo en los '
                  'ajustes del teléfono e intenta de nuevo.'
            : 'No se pudo abrir la cámara. Intenta de nuevo.',
      );
    }
    return picked?.readAsBytes();
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    capture.removeListener(_notify);
    submit.removeListener(_notify);
    super.dispose();
  }
}
