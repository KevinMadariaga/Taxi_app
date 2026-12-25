import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/vehicles/view_models/vehicles_view_model.dart';

import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

const _car = Vehicle(
  type: 'carro',
  photoUrl: 'https://example.com/c.webp',
  plate: 'ABC123',
  model: 'Spark',
  color: 'Rojo',
);

class _FailingStatus extends FakeDriverStatusRepository {
  @override
  Stream<DriverStatus> watch(String driverId) =>
      Stream.error(Exception('sin red'));
}

void main() {
  late FakeUserRepository users;
  late FakeDriverStatusRepository status;
  late VehiclesViewModel vm;

  setUp(() async {
    users = FakeUserRepository()
      ..account = const AccountProfile(
        driver: DriverProfile(id: 'u1', vehicleType: 'carro'),
        vehicles: [_car],
      );
    status = FakeDriverStatusRepository(
      status: const DriverStatus(
        cards: {
          'carro': VehicleCard(
            type: 'carro',
            plate: 'ABC123',
            state: CardState.approved,
          ),
        },
      ),
      program: const CommissionProgram(requiresCard: true),
    );
    vm = VehiclesViewModel(
      auth: FakeAuthRepository(currentUserId: 'u1'),
      users: users,
      status: status,
    );
    await pumpEventQueue();
  });

  tearDown(() => vm.dispose());

  test('la tarjeta de cada vehículo y la exigencia (004 RF-40)', () {
    expect(vm.cardOf(VehicleType.carro)?.state, CardState.approved);
    expect(vm.cardOf(VehicleType.moto), isNull);
    expect(vm.requiresCard, isTrue);
  });

  test('solo un vehículo nuevo o una placa distinta piden la tarjeta', () {
    expect(
      vm.needsCard((plate: 'abc 123', model: 'Otro', color: 'Azul')),
      isFalse,
    );
    expect(
      vm.needsCard((plate: 'XYZ987', model: 'Spark', color: 'Rojo')),
      isTrue,
    );
    vm.select(VehicleType.moto);
    expect(
      vm.needsCard((plate: 'MOT12A', model: 'NMAX', color: 'Negro')),
      isTrue,
    );
  });

  test(
    'solo cambiar la placa con la tarjeta aprobada la pierde (respuesta 26)',
    () {
      expect(
        vm.losesApprovedCard((plate: 'XYZ987', model: 'Spark', color: 'Rojo')),
        isTrue,
      );
      expect(
        vm.losesApprovedCard((plate: 'abc 123', model: 'Aveo', color: 'Rojo')),
        isFalse,
      );
      vm.select(VehicleType.moto);
      expect(
        vm.losesApprovedCard((plate: 'MOT12A', model: 'NMAX', color: 'Negro')),
        isFalse,
      );
    },
  );

  test('cambiar la placa sin tarjeta aprobada no la pierde', () async {
    status.emit(
      const DriverStatus(
        cards: {'carro': VehicleCard(type: 'carro', state: CardState.inReview)},
      ),
    );
    await pumpEventQueue();
    expect(
      vm.losesApprovedCard((plate: 'XYZ987', model: 'Spark', color: 'Rojo')),
      isFalse,
    );
  });

  test('con la tarjeta, el vehículo y las fotos van juntos', () async {
    final card = CardPhotos(
      front: Uint8List.fromList([1]),
      back: Uint8List.fromList([2]),
    );
    await vm.save.execute((
      form: (plate: 'xyz987', model: 'Spark', color: 'Rojo'),
      use: false,
      card: card,
    ));
    expect(users.savedVehicles.single.vehicle.plate, 'xyz987');
    expect(users.sentCards.single.type, 'carro');
    expect(users.sentCards.single.photos, same(card));
    expect(vm.savedOf(VehicleType.carro).plate, 'XYZ987');
  });

  test('sin cambio de placa se guarda sin tarjeta', () async {
    await vm.save.execute((
      form: (plate: 'ABC123', model: 'Aveo', color: 'Rojo'),
      use: false,
      card: null,
    ));
    expect(users.savedVehicles.single.vehicle.model, 'Aveo');
    expect(users.sentCards, isEmpty);
  });

  test('si falla, reintenta con las mismas fotos aunque ya salga en '
      'revisión; otra placa pide otras', () async {
    const form = (plate: 'XYZ987', model: 'Spark', color: 'Rojo');
    final card = CardPhotos(
      front: Uint8List.fromList([1]),
      back: Uint8List.fromList([2]),
    );
    expect(vm.unsentCard(form), isNull);
    users.driverWriteResult = const Result.error(NoConnectionException());
    await vm.save.execute((form: form, use: false, card: card));
    expect(vm.unsentCard(form), same(card));
    expect(
      vm.unsentCard((plate: 'OTR123', model: 'Spark', color: 'Rojo')),
      isNull,
    );
    // El servidor sí la guardó y solo se perdió la respuesta.
    status.emit(
      const DriverStatus(
        cards: {'carro': VehicleCard(type: 'carro', state: CardState.inReview)},
      ),
    );
    await pumpEventQueue();
    expect(vm.cardProblem(form), isNull);
    users.driverWriteResult = const Result.ok(null);
    await vm.save.execute((form: form, use: false, card: card));
    expect(users.sentCards.single.photos, same(card));
    expect(vm.unsentCard(form), isNull);
  });

  test('si las fotos no sirven, se toman de nuevo', () async {
    users.driverWriteResult = const Result.error(
      CardPhotosRejectedException('Una foto es muy pesada.'),
    );
    const form = (plate: 'XYZ987', model: 'Spark', color: 'Rojo');
    await vm.save.execute((
      form: form,
      use: false,
      card: CardPhotos(front: Uint8List(1), back: Uint8List(1)),
    ));
    expect(vm.unsentCard(form), isNull);
  });

  test('otra foto u otro modelo de un vehículo aprobado vuelve a revisión', () {
    const same = (plate: 'ABC123', model: ' spark ', color: 'Azul');
    const other = (plate: 'ABC123', model: 'Aveo', color: 'Rojo');
    expect(vm.backToReview(same), isFalse);
    expect(vm.backToReview(other), isTrue);
    // Con otra placa manda la tarjeta nueva; sin aprobar, ya lo revisan.
    expect(
      vm.backToReview((plate: 'XYZ987', model: 'Aveo', color: 'Rojo')),
      isFalse,
    );
    vm.select(VehicleType.moto);
    expect(vm.backToReview(other), isFalse);
  });

  test('sin saber el estado de la tarjeta no guarda otra foto ni modelo; el '
      'color, sí', () async {
    final unknown = VehiclesViewModel(
      auth: FakeAuthRepository(currentUserId: 'u1'),
      users: users,
      status: _FailingStatus(),
    );
    await pumpEventQueue();
    await unknown.save.execute((
      form: (plate: 'ABC123', model: 'Aveo', color: 'Rojo'),
      use: true,
      card: null,
    ));
    expect(unknown.save.error, isTrue);
    expect(users.savedVehicles, isEmpty);
    await unknown.save.execute((
      form: (plate: 'ABC123', model: 'Spark', color: 'Azul'),
      use: true,
      card: null,
    ));
    expect(users.savedVehicles, hasLength(1));
    unknown.dispose();
  });

  test('la placa del carro aprobado no vale para la moto', () {
    vm.select(VehicleType.moto);
    expect(
      vm.cardProblem((plate: 'abc 123', model: 'NMAX', color: 'Negro')),
      contains('Cada vehículo lleva su propia tarjeta'),
    );
    expect(
      vm.cardProblem((plate: 'MOT12A', model: 'NMAX', color: 'Negro')),
      isNull,
    );
  });

  group('cuándo no se puede guardar con tarjeta', () {
    const newPlate = (plate: 'XYZ987', model: 'Spark', color: 'Rojo');
    const inReview =
        'Ya hay una tarjeta de propiedad en revisión para este vehículo. '
        'Podrás cambiar la placa cuando un administrador la revise.';
    const unknown =
        'No se pudo comprobar tu tarjeta de propiedad. Revisa tu conexión e '
        'intenta de nuevo.';

    test('con otra en revisión no pide fotos ni guarda', () async {
      status.emit(
        const DriverStatus(
          cards: {
            'carro': VehicleCard(type: 'carro', state: CardState.inReview),
          },
        ),
      );
      await pumpEventQueue();
      expect(vm.cardProblem(newPlate), inReview);
      final card = CardPhotos(
        front: Uint8List.fromList([1]),
        back: Uint8List.fromList([2]),
      );
      await vm.save.execute((form: newPlate, use: false, card: card));
      expect(vm.save.error, isTrue);
      expect(users.savedVehicles, isEmpty);
    });

    test('sin saber el estado de la tarjeta, no cambia la placa', () async {
      expect(vm.cardProblem(newPlate), isNull);
      status.emitError(Exception('sin permiso'));
      await pumpEventQueue();
      expect(vm.cardProblem(newPlate), unknown);
      // Otro modelo tampoco: podría perder una aprobada.
      expect(
        vm.cardProblem((plate: 'ABC123', model: 'Aveo', color: 'Rojo')),
        isNotNull,
      );
      status.emit(DriverStatus.empty);
      await pumpEventQueue();
      expect(vm.cardProblem(newPlate), isNull);
    });

    test('antes de que cargue el estado tampoco', () async {
      final slow = VehiclesViewModel(
        auth: FakeAuthRepository(currentUserId: 'u1'),
        users: users,
        status: _NeverStatus(status),
      );
      await pumpEventQueue();
      expect(slow.cardProblem(newPlate), unknown);
      slow.dispose();
    });
  });
}

/// El estado del conductor nunca llega.
class _NeverStatus extends FakeDriverStatusRepository {
  _NeverStatus(FakeDriverStatusRepository base) : super(program: base.program);

  @override
  Stream<DriverStatus> watch(String uid) => const Stream.empty();
}
