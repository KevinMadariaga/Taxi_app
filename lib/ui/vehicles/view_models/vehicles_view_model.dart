import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/ui/core/vehicle_form.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// El carro y la moto del conductor. Solo recibe solicitudes del que tenga en
/// uso.
class VehiclesViewModel extends ChangeNotifier {
  VehiclesViewModel({
    required AuthRepository auth,
    required UserRepository users,
  }) : _auth = auth,
       _users = users {
    load = Command0(_load)..addListener(_notify);
    save = Command1(_save)..addListener(_notify);
    load.execute();
  }

  final AuthRepository _auth;
  final UserRepository _users;

  late final Command0<void> load;

  /// `use: true` guarda y además lo pone en uso.
  late final Command1<void, ({VehicleForm form, bool use})> save;

  VehicleType? _inUse;

  /// `null` hasta que carga: sin saberlo no se puede guardar.
  VehicleType? get inUse => _inUse;

  VehicleType _selected = VehicleType.carro;
  VehicleType get selected => _selected;
  bool get selectedInUse => _selected == _inUse;

  final _saved = <VehicleType, Vehicle>{};
  final _photos = <VehicleType, File>{};

  Vehicle savedOf(VehicleType type) =>
      _saved[type] ?? Vehicle(type: type.firestoreKey);

  bool isRegistered(VehicleType type) {
    final v = savedOf(type);
    return [v.photoUrl, v.plate, v.model, v.color].every((x) => x.isNotEmpty);
  }

  /// Foto nueva del vehículo elegido, aún sin guardar.
  File? get photo => _photos[_selected];

  VehicleErrors _errors = noVehicleErrors;
  VehicleErrors get errors => _errors;

  void select(VehicleType type) {
    if (type == _selected) return;
    _selected = type;
    clearErrors();
  }

  void clearErrors() {
    _errors = noVehicleErrors;
    _notify();
  }

  bool validate(VehicleForm form) {
    _errors = validateVehicle(
      form,
      type: _selected,
      hasPhoto: photo != null || savedOf(_selected).photoUrl.isNotEmpty,
    );
    _notify();
    return _errors == noVehicleErrors;
  }

  /// Devuelve el mensaje para mostrar si la foto no sirvió.
  Future<String?> pickPhoto(ImageSource source) async {
    final type = _selected;
    final (:photo, :problem) = await pickVehiclePhoto(source);
    if (photo != null) {
      _photos[type] = photo;
      clearErrors();
    }
    return problem;
  }

  Future<Result<void>> _load() async {
    final uid = _auth.currentUserId;
    if (uid == null) return const Result.error(AppException('Sin sesión.'));
    switch (await _users.getAccount(uid)) {
      case Error(:final error):
        return Result.error(error);
      case Ok(:final value):
        final driver = value.driver;
        final inUse = driver.isMoto ? VehicleType.moto : VehicleType.carro;
        for (final type in VehicleType.values) {
          for (final v in value.vehicles) {
            if (v.type == type.firestoreKey) _saved[type] = v;
          }
        }
        // Perfiles viejos: el vehículo en uso solo está en la raíz.
        _saved[inUse] ??= Vehicle(
          type: inUse.firestoreKey,
          photoUrl: driver.vehiclePhotoUrl ?? '',
          plate: driver.plate ?? '',
          model: driver.vehicleModel,
          color: driver.vehicleColor,
        );
        _inUse = _selected = inUse;
        return const Result.ok(null);
    }
  }

  Future<Result<void>> _save(({VehicleForm form, bool use}) request) async {
    final uid = _auth.currentUserId;
    if (uid == null) return const Result.error(AppException('Sin sesión.'));
    final type = _selected;
    final form = request.form;
    // El que ya está en uso se actualiza completo: guardando solo su ficha, el
    // pasajero seguía viendo la placa anterior.
    final use = request.use || selectedInUse;
    final result = await _users.saveVehicle(
      uid,
      VehicleChanges(
        type: type.firestoreKey,
        plate: form.plate,
        model: form.model,
        color: form.color,
        photo: _photos[type],
        photoUrl: savedOf(type).photoUrl,
      ),
      inUse: use,
    );
    switch (result) {
      case Error(:final error):
        return Result.error(error);
      case Ok(:final value):
        _saved[type] = Vehicle(
          type: type.firestoreKey,
          photoUrl: value,
          plate: form.plate.trim().toUpperCase(),
          model: form.model.trim(),
          color: form.color.trim(),
        );
        _photos.remove(type);
        if (use) _inUse = type;
        return const Result.ok(null);
    }
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    load.removeListener(_notify);
    save.removeListener(_notify);
    super.dispose();
  }
}
