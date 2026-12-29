import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/driver_wallet/view_models/driver_wallet_view_model.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_wallet_repository.dart';

void main() {
  late FakeDriverStatusRepository status;
  late FakeWalletRepository wallet;
  late FakeExternalAppsRepository apps;

  DriverWalletViewModel build() {
    final vm = DriverWalletViewModel(
      auth: FakeAuthRepository(currentUserId: 'u1'),
      status: status,
      wallet: wallet,
      externalApps: apps,
    )..start();
    addTearDown(vm.dispose);
    return vm;
  }

  setUp(() {
    status = FakeDriverStatusRepository(
      status: const DriverStatus(balance: 3000, firstTripPending: false),
    );
    wallet = FakeWalletRepository();
    apps = FakeExternalAppsRepository();
  });

  test(
    'carga saldo y las cinco recargas; elige la de \$10.000 (D-13)',
    () async {
      final vm = build();
      expect(vm.balance, isNull);
      await pumpEventQueue();
      expect(vm.balance, 3000);
      expect(vm.quotes.map((q) => q.amountToPay), [
        3000,
        6100,
        11200,
        16400,
        21600,
      ]);
      expect(vm.selected?.balance, 10000);
      vm.select(5000);
      expect(vm.selected?.amountToPay, 6100);
    },
  );

  test('si el servidor no trae la de \$10.000, elige la primera', () async {
    wallet.quotes = FakeWalletRepository().quotes
        .where((q) => q.balance != 10000)
        .toList();
    final vm = build();
    await pumpEventQueue();
    expect(vm.selected?.balance, 2000);
  });

  test('un pago abandonado deja de avisar cuando se aprueba otro', () async {
    const abandoned = Recharge(
      reference: 'r1',
      balance: 10000,
      status: RechargeStatus.pending,
    );
    Recharge second(RechargeStatus status) =>
        Recharge(reference: 'r2', balance: 5000, status: status);
    wallet.recharges = [second(RechargeStatus.pending), abandoned];
    final vm = build();
    await pumpEventQueue();
    expect(vm.pendingRecharge?.reference, 'r2');

    wallet.emitRecharges([second(RechargeStatus.approved), abandoned]);
    await pumpEventQueue();
    expect(vm.pendingRecharge, isNull);
    expect(vm.failedRecharge, isNull);

    // Si el banco lo sigue procesando, no se abandonó.
    wallet.emitRecharges([
      second(RechargeStatus.approved),
      const Recharge(
        reference: 'r1',
        balance: 10000,
        status: RechargeStatus.pending,
        paying: true,
      ),
    ]);
    await pumpEventQueue();
    expect(vm.pendingRecharge?.reference, 'r1');

    // Uno nuevo sin terminar sí avisa.
    wallet.emitRecharges([
      const Recharge(
        reference: 'r3',
        balance: 2000,
        status: RechargeStatus.pending,
      ),
      second(RechargeStatus.approved),
      abandoned,
    ]);
    await pumpEventQueue();
    expect(vm.pendingRecharge?.reference, 'r3');
  });

  test('los movimientos más viejos se cargan de 100 en 100', () async {
    wallet.movements = [
      for (var i = 0; i < 150; i++)
        WalletMovement(
          id: '$i',
          type: WalletMovementType.commission,
          amount: -400,
        ),
    ];
    final vm = build();
    await pumpEventQueue();
    expect(vm.movements, hasLength(100));
    expect(vm.hasOlderMovements, isTrue);
    vm.loadOlderMovements();
    expect(vm.loadingOlder, isTrue);
    await pumpEventQueue();
    expect(vm.movements, hasLength(150));
    expect((vm.hasOlderMovements, vm.loadingOlder), (false, false));
  });

  test('la página ya cargada no ocupa el lugar de la que viene', () async {
    List<WalletMovement> list(int n) => [
      for (var i = 0; i < n; i++)
        WalletMovement(
          id: '$i',
          type: WalletMovementType.commission,
          amount: -400,
        ),
    ];
    wallet.movements = list(250);
    final vm = build();
    await pumpEventQueue();
    vm.loadOlderMovements();
    await pumpEventQueue();
    expect(vm.movements, hasLength(200));

    wallet.offline = true;
    vm.loadOlderMovements();
    wallet.emitMovements(list(251));
    await pumpEventQueue();
    expect(vm.loadingOlder, isTrue);
    wallet.emitMovements(list(199));
    await pumpEventQueue();
    expect(vm.movements, hasLength(199));
  });

  group('si no cargan los más viejos', () {
    WalletMovement movement(int i) => WalletMovement(
      id: '$i',
      type: WalletMovementType.commission,
      amount: -400,
    );

    void expectListAlive(DriverWalletViewModel vm) {
      expect(vm.olderFailed, isTrue);
      expect(vm.loadingOlder, isFalse);
      expect(vm.hasOlderMovements, isTrue);
      expect(vm.movements, hasLength(100));
    }

    setUp(() => wallet.movements = [for (var i = 0; i < 150; i++) movement(i)]);

    test('error: avisa, la lista sigue viva y deja reintentar', () async {
      final vm = build();
      await pumpEventQueue();
      wallet.error = const AppException('sin conexión');
      vm.loadOlderMovements();
      await pumpEventQueue();
      expectListAlive(vm);

      wallet.emitMovements([movement(999), ...wallet.movements]);
      await pumpEventQueue();
      expect(vm.movements!.first.id, '999');

      wallet.error = null;
      vm.loadOlderMovements();
      expect(vm.olderFailed, isFalse);
      await pumpEventQueue();
      expect(vm.movements, hasLength(151));
      // La lista larga también sigue en vivo.
      wallet.emitMovements([movement(1000), ...wallet.movements]);
      await pumpEventQueue();
      expect(vm.movements, hasLength(152));
    });

    testWidgets('sin red: se rinde a los 15 s', (tester) async {
      final vm = build();
      await tester.pump();
      wallet.offline = true;
      vm.loadOlderMovements();
      await tester.pump(const Duration(seconds: 14));
      expect(vm.loadingOlder, isTrue);
      await tester.pump(const Duration(seconds: 2));
      expectListAlive(vm);
    });
  });

  test('sin recargas del servidor es un error claro', () async {
    wallet.quotes = const [];
    final vm = build();
    await pumpEventQueue();
    expect(vm.loadQuotes.error, isTrue);
    expect(vm.selected, isNull);

    wallet.quotes = FakeWalletRepository().quotes;
    await vm.loadQuotes.execute();
    expect(vm.selected?.balance, 10000);
  });

  test('pagar abre Wompi en el navegador y no toca el saldo', () async {
    final vm = build();
    await pumpEventQueue();
    vm.select(20000);
    await vm.pay.execute();
    expect(vm.pay.completed, isTrue);
    expect(wallet.createdRecharges, [20000]);
    expect(apps.links.single.host, 'checkout.wompi.co');
    // Al volver manda lo del servidor: sin cambios hasta que confirma.
    await pumpEventQueue();
    expect(vm.balance, 3000);
    status.emit(const DriverStatus(balance: 23000, firstTripPending: false));
    await pumpEventQueue();
    expect(vm.balance, 23000);
  });

  test('si no se abre el navegador o el servidor rechaza, avisa', () async {
    final vm = build();
    await pumpEventQueue();
    apps.succeed = false;
    await vm.pay.execute();
    expect(vm.pay.error, isTrue);

    wallet.error = const AppException('Tu cuenta no puede recargar.');
    await vm.pay.execute();
    expect(
      ((vm.pay.result! as Error).error as AppException).message,
      'Tu cuenta no puede recargar.',
    );
  });

  test('pago en proceso y pago que no se completó', () async {
    final vm = build();
    await pumpEventQueue();
    expect(vm.pendingRecharge, isNull);
    wallet.emitRecharges(const [
      Recharge(reference: 'r2', balance: 10000, status: RechargeStatus.pending),
      Recharge(
        reference: 'r1',
        balance: 20000,
        status: RechargeStatus.rejected,
      ),
    ]);
    await pumpEventQueue();
    expect(vm.pendingRecharge?.reference, 'r2');
    expect(vm.failedRecharge, isNull);

    wallet.emitRecharges(const [
      Recharge(reference: 'r3', balance: 10000, status: RechargeStatus.expired),
    ]);
    await pumpEventQueue();
    expect(vm.pendingRecharge, isNull);
    expect(vm.failedRecharge?.reference, 'r3');
  });
}
