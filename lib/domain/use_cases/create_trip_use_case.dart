import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/trip_client.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_stop.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// Pide el viaje. Si el cliente ya tiene uno activo devuelve ese, no crea otro.
class CreateTripUseCase {
  CreateTripUseCase({
    required AuthRepository auth,
    required UserRepository users,
    required LocationRepository location,
    required TripRequestRepository trips,
  }) : _auth = auth,
       _users = users,
       _location = location,
       _trips = trips;

  final AuthRepository _auth;
  final UserRepository _users;
  final LocationRepository _location;
  final TripRequestRepository _trips;

  // No sirven como dirección para el conductor: se busca la del punto.
  static const _genericOrigins = {
    '',
    'tu ubicacion',
    'ubicacion',
    'ubicacion actual',
    'mi ubicacion',
    'origen',
  };

  Future<Result<CreateTripOutcome>> call(TripDraft draft) async {
    final uid = _auth.currentUserId;
    if (uid == null || uid.isEmpty) {
      return const Result.error(AppException('No hay una sesión activa.'));
    }

    // Si no se puede comprobar, no se crea: quedarían dos viajes a la vez.
    // Programar no choca con un viaje en curso, pero uno a la vez.
    final scheduled = draft.scheduledFor != null;
    switch (await _trips.findActive(uid, scheduled: scheduled)) {
      case Error():
        return const Result.error(
          AppException(
            'No pudimos verificar si ya tienes un viaje en curso. '
            'Revisa tu conexión e intenta de nuevo.',
          ),
        );
      case Ok(value: final _?) when scheduled:
        return const Result.error(
          AppException(
            'Ya tienes un viaje programado. Cancélalo para programar otro.',
          ),
        );
      case Ok(value: final id?):
        return Result.ok(TripAlreadyActive(id));
      case Ok():
    }

    final payment = draft.paymentMethod.trim();
    final created = await _trips.create(
      TripDraft(
        origin: _withAddress(draft.origin, await _originAddress(draft.origin)),
        destination: _withAddress(
          draft.destination,
          _destinationAddress(draft.destination),
        ),
        vehicle: draft.vehicle,
        paymentMethod: payment.isEmpty ? 'Efectivo' : payment,
        comment: draft.comment.trim(),
        fare: draft.fare,
        scheduledFor: draft.scheduledFor,
      ),
      client: await _client(uid),
    );
    return switch (created) {
      Ok(:final value) => Result.ok(TripCreated(value)),
      Error(error: IdentityRequiredException(:final state)) => Result.ok(
        TripNeedsIdentity(state ?? IdentityState.unverified),
      ),
      Error(:final error) => Result.error(error),
    };
  }

  /// Manda el perfil: el nombre y la foto de Google o Apple se quedan como
  /// estaban al registrarse aunque el cliente los cambie en la app.
  Future<TripClient> _client(String uid) async {
    final profile = switch (await _users.getAccount(uid)) {
      Ok(:final value) => value,
      Error() => null,
    };
    final identity = _auth.currentIdentity;
    final names = [
      if ((profile?.firstName ?? '').isNotEmpty)
        '${profile!.firstName} ${profile.lastName}',
      identity?.displayName ?? '',
      _nameFromEmail(identity?.email ?? ''),
    ].map((name) => name.trim());
    final photo = profile?.photoUrl ?? '';
    return TripClient(
      id: uid,
      name: names.firstWhere(
        (name) => name.isNotEmpty,
        orElse: () => 'Cliente',
      ),
      photoUrl: photo.isNotEmpty ? photo : identity?.photoUrl?.trim() ?? '',
    );
  }

  static String _nameFromEmail(String email) => email
      .split('@')
      .first
      .split(RegExp(r'[._\-+\s]+'))
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');

  static TripStop _withAddress(TripStop stop, String address) =>
      TripStop(position: stop.position, name: stop.name, address: address);

  Future<String> _originAddress(TripStop origin) async {
    for (final text in [origin.address.trim(), origin.name.trim()]) {
      if (_genericOrigins.contains(_plain(text))) continue;
      final short = formatearDireccion(text);
      return short.isEmpty ? text : short;
    }
    final found = formatearDireccion(
      await _location.addressFor(origin.position),
    );
    return found.isEmpty ? textoSinDireccion : found;
  }

  static String _destinationAddress(TripStop destination) => [
    formatearDireccion(destination.address),
    formatearDireccion(destination.name),
  ].firstWhere((text) => text.isNotEmpty, orElse: () => textoSinDireccion);

  static String _plain(String text) => text
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
