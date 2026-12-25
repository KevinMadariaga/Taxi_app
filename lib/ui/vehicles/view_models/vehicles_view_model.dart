import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/core/vehicle_form.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// El carro y la moto del conductor. Solo recibe solicitudes del que tenga en
/// uso. Un vehículo nuevo o una placa nueva se guardan con su tarjeta de
/// propiedad (004 RF-40).
class VehiclesViewModel extends ChangeNotifier {
  VehiclesViewModel({
    required AuthRepository auth,
    required UserRepository users,
    required DriverStatusRepository status,
  }) : _auth = auth,
       _users = users {
    load = Command0(_load)..addListener(_notify);
    save = Command1(_save)..addListener(_notify);
    load.execute();
    if (auth.currentUserId case final uid?) {
      _statusSub = status
          .watch(uid)
          .listen(
            (value) {
              _cards = value.cards;
              _cardsKnown = true;
              _notify();
            },
            onError: (Object _) {
              _cardsKnown = false;
              _notify();
            },
          );
      _programSub = status.watchProgram().listen((value) {
        _requiresCard = value.requiresCard;
        _notify();
      }, onError: (Object _) {});
    }
  }

  final AuthRepository _auth;
  final UserRepository _users;
  StreamSubscription<DriverStatus>? _statusSub;
  StreamSubscription<CommissionProgram>? _programSub;

  late final Command0<void> load;

  /// `use: true` guarda y además lo pone en uso. [card]: las fotos de la
  /// tarjeta, si [needsCard].
  late final Command1<void, ({VehicleForm form, bool use, CardPhotos? card})>
  save;

  Map<String, VehicleCard> _cards = const {};

  /// Sin el estado de las tarjetas (no cargó o falló) no se sabe si cambiar
  /// la placa pierde una aprobada (respuesta 26).
  bool _cardsKnown = false;

  /// Tarjeta de propiedad del vehículo; `null` si nunca envió una.
  VehicleCard? cardOf(VehicleType type) => _cards[type.firestoreKey];

  bool _requiresCard = false;

  /// `config/comision.exigirTarjeta`: cambia el texto del diálogo de RF-40.
  bool get requiresCard => _requiresCard;

  /// Vehículo nuevo o placa distinta de la guardada: no se guarda sin la
  /// tarjeta (RF-40). Marca, modelo, color o foto, no.
  bool needsCard(VehicleForm form) {
    final saved = _plate(savedOf(_selected).plate);
    return saved.isEmpty || _plate(form.plate) != saved;
  }

  /// Cambiar la placa de un vehículo con la tarjeta aprobada la invalida
  /// (respuesta 26): el diálogo de RF-40 lo advierte.
  bool losesApprovedCard(VehicleForm form) =>
      savedOf(_selected).plate.isNotEmpty &&
      needsCard(form) &&
      cardOf(_selected)?.state == CardState.approved;

  /// Otra foto u otro modelo de un vehículo aprobado: el servidor lo devuelve
  /// a revisión con la misma tarjeta (`perdidasPorPerfil`).
  bool backToReview(VehicleForm form) =>
      cardOf(_selected)?.state == CardState.approved &&
      !needsCard(form) &&
      _changesReviewed(form);

  /// Otra foto u otro modelo que los guardados.
  bool _changesReviewed(VehicleForm form) =>
      photo != null ||
      form.model.trim().toLowerCase() !=
          savedOf(_selected).model.trim().toLowerCase();

  ({VehicleType type, String plate, CardPhotos photos})? _unsent;

  /// Las fotos de un guardado que falló, si [form] es el mismo vehículo y la
  /// misma placa: se reintenta con ellas, sin volver a la cámara.
  CardPhotos? unsentCard(VehicleForm form) => switch (_unsent) {
    (:final type, :final plate, :final photos)
        when type == _selected && plate == _plate(form.plate) =>
      photos,
    _ => null,
  };

  /// Por qué [form] no se puede guardar con una tarjeta nueva, antes de pedir
  /// las fotos: otra en revisión del mismo vehículo (el servidor la rechaza)
  /// o, al cambiar la placa, la foto o el modelo, el estado de la tarjeta sin
  /// cargar (no se sabe si pierde una aprobada).
  String? cardProblem(VehicleForm form) {
    // Reintento: la que está en revisión puede ser esta misma, si solo se
    // perdió la respuesta. Lo decide el servidor por su `envioId`.
    if (unsentCard(form) != null) return null;
    final unknown = !_cardsKnown && savedOf(_selected).plate.isNotEmpty
        ? 'No se pudo comprobar tu tarjeta de propiedad. Revisa tu '
              'conexión e intenta de nuevo.'
        : null;
    if (!needsCard(form)) return _changesReviewed(form) ? unknown : null;
    final plate = _plate(form.plate);
    for (final MapEntry(key: type, value: card) in _cards.entries) {
      if (type != _selected.firestoreKey &&
          _plate(card.plate) == plate &&
          (card.state == CardState.approved ||
              card.state == CardState.inReview)) {
        return 'Esa placa ya es de tu otro vehículo. Cada vehículo lleva su '
            'propia tarjeta de propiedad.';
      }
    }
    if (cardOf(_selected)?.state == CardState.inReview) {
      return 'Ya hay una tarjeta de propiedad en revisión para este vehículo. '
          'Podrás cambiar la placa cuando un administrador la revise.';
    }
    return unknown;
  }

  // Como `normalizarPlaca` de `functions/tarjetas.js`.
  static String _plate(String plate) =>
      plate.replaceAll(RegExp(r'\s'), '').toUpperCase();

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

  Future<Result<void>> _save(
    ({VehicleForm form, bool use, CardPhotos? card}) request,
  ) async {
    final uid = _auth.currentUserId;
    if (uid == null) return const Result.error(AppException('Sin sesión.'));
    final type = _selected;
    final form = request.form;
    if (cardProblem(form) case final problem?) {
      return Result.error(AppException(problem));
    }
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
      card: request.card,
    );
    switch (result) {
      case Error(:final error):
        if (request.card case final card?) {
          _unsent = error is CardPhotosRejectedException
              ? null
              : (type: type, plate: _plate(form.plate), photos: card);
        }
        return Result.error(error);
      case Ok(:final value):
        _unsent = null;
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
    _statusSub?.cancel();
    _programSub?.cancel();
    load.removeListener(_notify);
    save.removeListener(_notify);
    super.dispose();
  }
}
