import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository_firebase.dart';
import 'package:taxi_app/data/services/wallet/wallet_service.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/functions_error.dart';

void main() {
  WalletRepositoryFirebase repoWith(
    Future<Object?> Function(String name, Map<String, Object?> data) call,
  ) => WalletRepositoryFirebase(
    service: WalletService(firestore: FakeFirebaseFirestore(), call: call),
  );

  test('cotizar y crear recarga devuelven Result.ok', () async {
    final repo = repoWith(
      (name, _) async => name == 'cotizarRecargas'
          ? {
              'recargas': [
                {'saldo': 10000, 'bono': 0, 'costo': 1200, 'montoPagar': 11200},
              ],
            }
          : {
              'referencia': 'r1',
              'url': 'https://checkout.wompi.co/p/',
              'saldo': 10000,
              'bono': 0,
              'montoPagar': 11200,
            },
    );
    final quote = await repo.quote();
    expect((quote as Ok).value.single.amountToPay, 11200);
    final checkout = await repo.createRecharge(10000);
    expect((checkout as Ok).value, 'https://checkout.wompi.co/p/');
  });

  test('los errores de las funciones son Result.error en español', () async {
    final repo = repoWith(
      (_, _) async => throw functionsError(
        'failed-precondition',
        message: 'Tu cuenta todavía no puede recargar saldo.',
        details: {'motivo': 'no_habilitado'},
      ),
    );
    final result = await repo.createRecharge(10000);
    expect(result, isA<Error>());
    final error = (result as Error).error;
    expect(error, isA<AppException>());
    expect('$error', 'Tu cuenta todavía no puede recargar saldo.');
    expect(await repo.quote(), isA<Error>());
  });

  test('una excepción inesperada tampoco se escapa', () async {
    final repo = repoWith((_, _) async => throw StateError('roto'));
    final result = await repo.quote();
    expect(result, isA<Error>());
    expect('${(result as Error).error}', isNot(contains('roto')));
  });
}
