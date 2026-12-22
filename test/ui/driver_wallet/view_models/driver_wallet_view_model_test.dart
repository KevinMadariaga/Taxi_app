import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/recharge.dart';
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
