import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/vehicle_card/view_models/vehicle_card_view_model.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

void main() {
  late FakeUserRepository users;
  late List<Uint8List?> shots;

  VehicleCardViewModel build({bool submits = false}) => VehicleCardViewModel(
    type: 'moto',
    submits: submits,
    auth: FakeAuthRepository(currentUserId: 'u1'),
    users: users,
    takePhoto: () async => shots.removeAt(0),
  );

  Uint8List bytes(int v) => Uint8List.fromList([v]);

  setUp(() {
    users = FakeUserRepository();
    shots = [];
  });

  test('frente y reverso, con vista previa de cada una', () async {
    final vm = build();
    expect(vm.side, CardSide.front);
    expect(vm.preview, isNull);
    shots = [bytes(1), bytes(2)];
    await vm.capture.execute();
    expect(vm.preview, bytes(1));
    vm.usePhoto();
    expect(vm.side, CardSide.back);
    expect(vm.preview, isNull);
    expect(vm.photos, isNull);
    await vm.capture.execute();
    vm.usePhoto();
    expect(vm.photos!.front, bytes(1));
    expect(vm.photos!.back, bytes(2));
  });

  test('"Repetir" reemplaza la foto', () async {
    final vm = build();
    shots = [bytes(1), bytes(9)];
    await vm.capture.execute();
    await vm.capture.execute();
    expect(vm.preview, bytes(9));
  });

  test('cancelar la cámara no cambia nada', () async {
    final vm = build();
    shots = [bytes(1), null];
    await vm.capture.execute();
    await vm.capture.execute();
    expect(vm.preview, bytes(1));
    expect(vm.capture.completed, isTrue);
  });

  test('sin permiso de cámara: error y sin foto', () async {
    final vm = VehicleCardViewModel(
      type: 'carro',
      auth: FakeAuthRepository(currentUserId: 'u1'),
      users: users,
      takePhoto: () async => throw const AppException('sin permiso'),
    );
    await vm.capture.execute();
    expect(vm.capture.error, isTrue);
    expect((vm.capture.result! as Error).error.toString(), 'sin permiso');
    expect(vm.preview, isNull);
  });

  test('"Usar foto" sin foto no avanza', () {
    final vm = build();
    vm.usePhoto();
    expect(vm.side, CardSide.front);
  });

  group('tarjeta suelta', () {
    test('envía las dos fotos del tipo', () async {
      final vm = build(submits: true);
      shots = [bytes(1), bytes(2)];
      await vm.capture.execute();
      vm.usePhoto();
      await vm.capture.execute();
      vm.usePhoto();
      await vm.submit.execute();
      expect(vm.submit.completed, isTrue);
      expect(users.sentCards.single.type, 'moto');
      expect(users.sentCards.single.photos!.back, bytes(2));
    });

    test('sin red no envía nada y conserva las fotos', () async {
      users.driverWriteResult = Result.error(Exception('unavailable'));
      final vm = build(submits: true);
      shots = [bytes(1), bytes(2)];
      await vm.capture.execute();
      vm.usePhoto();
      await vm.capture.execute();
      vm.usePhoto();
      await vm.submit.execute();
      expect(vm.submit.error, isTrue);
      expect(users.sentCards, isEmpty);
      expect(vm.photos, isNotNull);
    });

    test('sin las dos fotos no envía', () async {
      final vm = build(submits: true);
      await vm.submit.execute();
      expect(users.driverCalls, isEmpty);
    });
  });
}
