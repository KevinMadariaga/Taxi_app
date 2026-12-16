import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// En pesos.
const activationPrice = 1000;
const nequiAccount = '3152987320';
const bancolombiaAccount = '912-614617-52';

/// Cómo activa el conductor su servicio: qué le falta y el comprobante.
class DriverActivationViewModel extends ChangeNotifier {
  DriverActivationViewModel({
    required AuthRepository auth,
    required UserRepository users,
    required ExternalAppsRepository externalApps,
    Future<File?> Function(ImageSource source)? pickImage,
  }) : _externalApps = externalApps {
    final userId = auth.currentUserId;
    sendReceipt = Command1((source) async {
      if (userId == null) return const Result.error(_notSent);
      final File? receipt;
      try {
        receipt = await (pickImage ?? _pickImage)(source);
      } catch (e, st) {
        ErrorReporter.report(e, st, reason: 'comprobante');
        return const Result.error(
          AppException('No se pudo abrir la foto. Revisa los permisos.'),
        );
      }
      // No eligió ninguna.
      if (receipt == null) return const Result.ok(false);
      final result = await users.sendReceipt(userId, receipt);
      if (result is Error<void>) return const Result.error(_notSent);
      _isInReview = true;
      return const Result.ok(true);
    })..addListener(notifyListeners);
    _load(userId, users);
  }

  static const _notSent = AppException(
    'No se envió el comprobante. Revisa tu conexión e intenta de nuevo.',
  );

  static Future<File?> _pickImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1600,
      maxHeight: 2400,
    );
    return picked == null ? null : File(picked.path);
  }

  /// Elige la foto y la envía; `false` si no eligió ninguna.
  late final Command1<bool, ImageSource> sendReceipt;

  bool _isInReview = false;

  /// Ya envió el comprobante y falta que lo aprueben.
  bool get isInReview => _isInReview;

  final ExternalAppsRepository _externalApps;
  bool _disposed = false;

  AccountProfile? _profile;

  /// `null` mientras carga, o si no se pudo leer: los requisitos salen sin
  /// marcar.
  bool? get hasPhoto => _has(_profile?.photoUrl);
  bool? get hasVehiclePhoto => _has(_profile?.driver.vehiclePhotoUrl);
  bool? get hasPlate => _has(_profile?.driver.plate);

  bool? _has(String? value) =>
      _profile == null ? null : (value ?? '').isNotEmpty;

  Future<void> _load(String? userId, UserRepository users) async {
    if (userId == null) return;
    final result = await users.getAccount(userId);
    if (_disposed) return;
    if (result case Ok(:final value)) {
      _profile = value;
      _isInReview = _isInReview || value.isReceiptInReview;
      notifyListeners();
    }
  }

  /// `false` si no se pudo abrir WhatsApp.
  Future<bool> writeOnWhatsApp() => _externalApps.openWhatsApp(
    phone: AppConstants.whatsappContacto,
    message: activationMessage(_profile),
  );

  @override
  void dispose() {
    _disposed = true;
    sendReceipt.removeListener(notifyListeners);
    super.dispose();
  }
}

/// Dice quién es y con qué vehículo, para que el administrador lo encuentre en
/// el panel sin tener que preguntar.
String activationMessage(AccountProfile? profile) {
  final driver = profile?.driver;
  final name = '${profile?.firstName ?? ''} ${profile?.lastName ?? ''}'.trim();
  final phone = profile?.phone ?? '';
  final plate = (driver?.plate ?? '').toUpperCase();
  return [
    'Hola, quiero activar el servicio de conductor en Ride.',
    '',
    'Soy ${name.isEmpty ? 'un conductor registrado' : name} y me registré en '
        'la app como conductor.',
    if (phone.isNotEmpty) 'Celular: $phone',
    if (driver != null)
      'Vehículo: ${[Vehicle(type: driver.vehicleType ?? 'carro').label, driver.vehicleModel, driver.vehicleColor].where((part) => part.isNotEmpty).join(' ')}'
          '${plate.isEmpty ? '' : ' — placa $plate'}',
    '',
    'Adjunto el comprobante de pago de la activación. ¡Gracias!',
  ].join('\n');
}
