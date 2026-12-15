import 'dart:io';

import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/user_snapshot.dart';
import 'package:taxi_app/utils/result.dart';

/// Perfil del usuario en `usuarios/{uid}` (cliente, conductor y admin).
abstract class UserRepository {
  Future<Result<AppUser?>> getUser(String uid);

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

  /// Guarda la última ubicación del cliente en su perfil.
  Future<Result<void>> updateLocation(String uid, Coordinates position);

  Future<Result<void>> completeClientProfile({
    required String uid,
    required String firstName,
    required String lastName,
    required String phone,
    required String photoUrl,
    String? email,
  });

  /// Perfil del conductor en vivo.
  Stream<DriverProfile> watchDriver(String uid);

  /// Conecta o desconecta al conductor. Sin red devuelve `Error`.
  Future<Result<void>> setDriverAvailable(String uid, bool available);

  /// Desactiva la membresía al vencer el plazo (se puede repetir).
  Future<Result<void>> expireMembership(String uid);

  /// El conductor vuelve a ser cliente. Sin red devuelve `Error`.
  Future<Result<void>> switchToClient(String uid);
}
