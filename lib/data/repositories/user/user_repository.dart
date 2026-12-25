import 'dart:io';

import 'package:taxi_app/core/modelos/contacto_emergencia.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/user_snapshot.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/result.dart';

/// Perfil del usuario en `usuarios/{uid}` (cliente, conductor y admin).
abstract class UserRepository {
  Future<Result<AppUser?>> getUser(String uid);

  /// Perfil completo para la pantalla Cuenta.
  Future<Result<AccountProfile>> getAccount(String uid);

  /// Guarda el perfil editado. La foto vieja se borra solo cuando la
  /// nueva ya quedó guardada. Sin red devuelve `Error`.
  Future<Result<void>> updateProfile(String uid, ProfileChanges changes);

  Future<Result<List<ContactoEmergencia>>> getEmergencyContacts(String uid);

  /// Reemplaza la lista completa.
  Future<Result<void>> saveEmergencyContacts(
    String uid,
    List<ContactoEmergencia> contacts,
  );

  /// Borra el perfil de `usuarios`. Un `AppException` trae el motivo para
  /// mostrar. Sin red devuelve `Error` y no borra nada.
  Future<Result<void>> deleteProfile(String uid);

  /// Perfil al abrir la app. `Error(NoConnectionException)` si no hay red.
  Future<Result<UserSnapshot>> getUserForStartup(String uid);

  /// Perfil tras iniciar sesión; si la cuenta es nueva, la crea como cliente.
  Future<Result<AppUser>> ensureClientProfile({
    required String uid,
    required String? displayName,
    required String? email,
  });

  /// Sube la foto de perfil y devuelve su URL.
  Future<Result<String>> uploadProfilePhoto({
    required String uid,
    required File photo,
  });

  Future<Result<void>> completeClientProfile({
    required String uid,
    required String firstName,
    required String lastName,
    required String phone,
    required String photoUrl,
    String? email,
  });

  /// Promedio y cantidad de calificaciones del conductor, sacados de todos sus
  /// viajes. También los lleva el servidor al recibir cada una.
  Future<Result<void>> saveDriverRating(
    String uid, {
    required double average,
    required int count,
  });

  /// Perfil del conductor en vivo.
  Stream<DriverProfile> watchDriver(String uid);

  /// Conecta o desconecta al conductor. Sin red devuelve `Error`.
  Future<Result<void>> setDriverAvailable(String uid, bool available);

  /// Guarda un vehículo y devuelve la URL de su foto. Con [inUse] queda como
  /// el que ve el pasajero. Vehículo nuevo o placa nueva: con [card], y lo
  /// escribe el servidor con la tarjeta en revisión (004 RF-40); sin cambio
  /// de placa, sin [card]. Sin red devuelve `Error`.
  Future<Result<String>> saveVehicle(
    String uid,
    VehicleChanges vehicle, {
    required bool inUse,
    CardPhotos? card,
  });

  /// Un cliente se registra como conductor y pide su activación, con la
  /// tarjeta de propiedad: [card] o [cardSubmissionId], el de una tarjeta
  /// suelta o aprobada de ese tipo con la misma placa. Si esa ya no vale,
  /// `Error(CardChangedException)`. Sin red devuelve `Error`.
  Future<Result<void>> registerDriver(
    String uid,
    VehicleChanges vehicle, {
    CardPhotos? card,
    String? cardSubmissionId,
  });

  /// Tarjeta del vehículo [type] que ya tiene (004 RF-41).
  Future<Result<void>> submitCard(String uid, String type, CardPhotos card);

  /// Abrió "Ser conductor": si no lo envía, se le recuerda con un aviso.
  Future<Result<void>> markDriverRegistrationStarted(String uid);

  /// El cliente que ya registró su vehículo entra como conductor. Sin red
  /// devuelve `Error`.
  Future<Result<void>> switchToDriver(String uid);

  /// El conductor vuelve a ser cliente. Sin red devuelve `Error`.
  Future<Result<void>> switchToClient(String uid);
}
