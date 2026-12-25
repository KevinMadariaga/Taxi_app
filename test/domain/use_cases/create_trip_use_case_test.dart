import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/auth_identity.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_stop.dart';
import 'package:taxi_app/domain/use_cases/create_trip_use_case.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_location_repository.dart';
import '../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

void main() {
  late FakeAuthRepository auth;
  late FakeUserRepository users;
  late FakeTripRequestRepository trips;

  setUp(() {
    auth = FakeAuthRepository(currentUserId: 'u1');
    users = FakeUserRepository();
    trips = FakeTripRequestRepository();
  });

  Future<Result<CreateTripOutcome>> create({
    String originName = 'Tu ubicación',
    String originAddress = '',
    String destinationName = 'Terminal',
    String destinationAddress = '',
    String payment = '',
    DateTime? scheduledFor,
    String found = 'Calle 10, Centro',
  }) =>
      CreateTripUseCase(
        auth: auth,
        users: users,
        location: FakeLocationRepository(address: found),
        trips: trips,
      )(
        TripDraft(
          origin: TripStop(
            position: const Coordinates(8.24, -73.35),
            name: originName,
            address: originAddress,
          ),
          destination: TripStop(
            position: const Coordinates(8.25, -73.36),
            name: destinationName,
            address: destinationAddress,
          ),
          vehicle: VehicleType.moto,
          paymentMethod: payment,
          comment: ' portón ',
          fare: '5000',
          scheduledFor: scheduledFor,
        ),
      );

  group('no crea otro viaje', () {
    test('sin sesión', () async {
      auth.currentUserId = null;
      expect('${(await create() as Error).error}', contains('sesión'));
      expect(trips.drafts, isEmpty);
    });

    test('con uno en curso: devuelve ese', () async {
      trips.activeResult = const Result.ok('viejo');
      final outcome = (await create() as Ok<CreateTripOutcome>).value;
      expect((outcome as TripAlreadyActive).requestId, 'viejo');
      expect(trips.drafts, isEmpty);
    });

    test('si no se pudo comprobar', () async {
      trips.activeResult = Result.error(Exception('unavailable'));
      expect('${(await create() as Error).error}', contains('verificar'));
      expect(trips.drafts, isEmpty);
    });

    test('con uno ya programado', () async {
      trips.activeResult = const Result.ok('p1');
      final result = await create(scheduledFor: DateTime(2027));
      expect('${(result as Error).error}', contains('programado'));
      expect(trips.calls, ['programado']);
      expect(trips.drafts, isEmpty);
    });
  });

  group('identidad (004 RF-7, RF-8)', () {
    test('sin validar con la llave encendida: TripNeedsIdentity', () async {
      trips.createResult = const Result.error(
        IdentityRequiredException(IdentityState.rejected),
      );
      final outcome = (await create() as Ok<CreateTripOutcome>).value;
      expect((outcome as TripNeedsIdentity).state, IdentityState.rejected);
    });

    test('otro error sigue siendo error', () async {
      trips.createResult = Result.error(Exception('red'));
      expect(await create(), isA<Error<CreateTripOutcome>>());
    });
  });

  group('el cliente que ve el conductor', () {
    test('es el del perfil, no el de Google', () async {
      auth.currentIdentity = const AuthIdentity(
        uid: 'u1',
        displayName: 'Ana Vieja',
        photoUrl: 'google',
      );
      users.account = const AccountProfile(
        driver: DriverProfile(id: 'u1'),
        firstName: 'Ana',
        lastName: 'Pérez',
        photoUrl: 'propia',
      );
      await create();
      expect(trips.clients.single.id, 'u1');
      expect(trips.clients.single.name, 'Ana Pérez');
      expect(trips.clients.single.photoUrl, 'propia');
    });

    test('sin perfil: Google, el correo o "Cliente"', () async {
      users.account = null;
      auth.currentIdentity = const AuthIdentity(
        uid: 'u1',
        displayName: 'Solo Auth',
        email: 'juan.perez@example.com',
        photoUrl: 'google',
      );
      await create();
      auth.currentIdentity = const AuthIdentity(
        uid: 'u1',
        email: 'juan.perez@example.com',
      );
      await create();
      auth.currentIdentity = null;
      await create();
      expect(trips.clients.map((c) => c.name), [
        'Solo Auth',
        'Juan Perez',
        'Cliente',
      ]);
      expect(trips.clients.first.photoUrl, 'google');
      expect(trips.clients.last.photoUrl, '');
    });
  });

  group('direcciones', () {
    test('un origen genérico se busca por el punto', () async {
      await create();
      expect(trips.drafts.single.origin.address, 'Calle 10, Centro');
    });

    test('si no se encuentra, nunca coordenadas', () async {
      await create(found: '', destinationName: '');
      expect(trips.drafts.single.origin.address, textoSinDireccion);
      expect(trips.drafts.single.destination.address, textoSinDireccion);
    });

    test('una conocida se usa sin la ciudad', () async {
      await create(
        originAddress: 'Cra 7 #1-2, Ocaña, Norte de Santander',
        destinationAddress: 'Parque, Centro, Ocaña, Norte de Santander',
      );
      final draft = trips.drafts.single;
      expect(draft.origin.address, 'Cra 7 #1-2');
      expect(draft.destination.address, 'Parque, Centro');
    });
  });

  test('completa el pago y limpia la nota', () async {
    final outcome = (await create() as Ok<CreateTripOutcome>).value;
    expect((outcome as TripCreated).requestId, 's1');
    expect(trips.drafts.single.paymentMethod, 'Efectivo');
    expect(trips.drafts.single.comment, 'portón');
  });
}
