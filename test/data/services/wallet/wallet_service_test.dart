import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/services/wallet/wallet_service.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../../testing/fakes/functions_error.dart';

void main() {
  final now = DateTime(2026, 12, 21, 10);
  late FakeFirebaseFirestore db;

  setUp(() => db = FakeFirebaseFirestore());

  WalletService serviceWith(
    Future<Object?> Function(String name, Map<String, Object?> data) call,
  ) => WalletService(firestore: db, call: call);

  CollectionReference<Map<String, dynamic>> movements(String uid) =>
      db.collection('conductores_estado').doc(uid).collection('movimientos');

  group('movimientos (RF-4, RF-15, RF-31)', () {
    test(
      'del más reciente al más viejo, con los campos del servidor',
      () async {
        await movements('d1').doc('recarga_r1').set({
          'tipo': 'recarga',
          'monto': 10000,
          'saldoResultante': 10000,
          'referencia': 'r1',
          'creadoEn': Timestamp.fromDate(now),
        });
        await movements('d1').doc('comision_s1').set({
          'tipo': 'comision',
          'monto': -600,
          'saldoResultante': 9400,
          'solicitudId': 's1',
          'valorCarrera': 6000,
          'porcentaje': 10,
          'asumidoPorRide': 0,
          'creadoEn': Timestamp.fromDate(now.add(const Duration(hours: 1))),
        });
        await movements('d1').doc('a1').set({
          'tipo': 'ajuste',
          'monto': 500,
          'saldoResultante': 9900,
          'motivo': 'Cobro repetido',
          'creadoEn': Timestamp.fromDate(now.add(const Duration(hours: 2))),
        });
        await movements('d2').doc('x').set({'tipo': 'recarga', 'monto': 1});

        final list = await serviceWith(
          (_, _) async => null,
        ).watchMovements('d1').first;
        expect(list.map((m) => m.id), ['a1', 'comision_s1', 'recarga_r1']);
        expect(list.map((m) => m.type), [
          WalletMovementType.adjustment,
          WalletMovementType.commission,
          WalletMovementType.recharge,
        ]);
        final commission = list[1];
        expect(commission.amount, -600);
        expect(commission.balanceAfter, 9400);
        expect(commission.tripId, 's1');
        expect(commission.tripFare, 6000);
        expect(commission.percentage, 10);
        expect(commission.absorbedByRide, 0);
        expect(list[0].reason, 'Cobro repetido');
        expect(list[2].reference, 'r1');
        expect(list[2].createdAt, now);
      },
    );

    test('primera carrera, bono, revisión y tipo desconocido', () async {
      await movements('d1').doc('comision_s0').set({
        'tipo': 'primera_carrera',
        'monto': 0,
        'creadoEn': Timestamp.fromDate(now),
      });
      await movements('d1').doc('bono_r1').set({
        'tipo': 'bono',
        'monto': 1000,
        'creadoEn': Timestamp.fromDate(now),
      });
      await movements('d1').doc('revision_s2').set({
        'tipo': 'comision',
        'monto': 0,
        'revisar': true,
        'creadoEn': Timestamp.fromDate(now),
      });
      await movements('d1').doc('z').set({
        'tipo': 'algo_nuevo',
        'monto': 0,
        'creadoEn': Timestamp.fromDate(now),
      });
      final byId = {
        for (final m in await serviceWith(
          (_, _) async => null,
        ).watchMovements('d1').first)
          m.id: m,
      };
      expect(byId['comision_s0']!.type, WalletMovementType.firstTrip);
      expect(byId['bono_r1']!.type, WalletMovementType.bonus);
      expect(byId['revision_s2']!.underReview, isTrue);
      expect(byId['comision_s0']!.underReview, isFalse);
      expect(byId['z']!.type, WalletMovementType.other);
    });

    test('comisión de una carrera: null hasta que el servidor cobra', () async {
      final seen = <WalletMovement?>[];
      final sub = serviceWith(
        (_, _) async => null,
      ).watchCommission('d1', 's1').listen(seen.add);
      await pumpEventQueue();
      expect(seen, [isNull]);
      await movements('d1').doc('comision_s1').set({
        'tipo': 'comision',
        'monto': -600,
        'saldoResultante': 9400,
        'valorCarrera': 6000,
        'porcentaje': 10,
      });
      await pumpEventQueue();
      await sub.cancel();
      expect(seen.last?.amount, -600);
      expect(seen.last?.balanceAfter, 9400);
    });
  });

  group('recargas (RF-27)', () {
    test('dice si Wompi tiene un pago en curso', () async {
      for (final (id, transactions) in [
        ('sin', <String, String>{}),
        ('curso', {'t1': 'DECLINED', 't2': 'PENDING'}),
      ]) {
        await db.collection('recargas').doc(id).set({
          'conductorId': id,
          'estado': 'pendiente',
          'transacciones': transactions,
          'creadoEn': Timestamp.fromDate(now),
        });
      }
      final service = WalletService(firestore: db);
      expect((await service.watchRecharges('sin').first).single.paying, false);
      expect((await service.watchRecharges('curso').first).single.paying, true);
    });

    test('recuerda el aviso de abono fallido que se cerró', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final service = WalletService(firestore: db);
      expect(await service.readDismissedRecharge(), isNull);
      await service.saveDismissedRecharge('r1');
      expect(await service.readDismissedRecharge(), 'r1');
    });

    test('solo las del conductor, de la más reciente a la más vieja', () async {
      await db.collection('recargas').doc('r1').set({
        'conductorId': 'd1',
        'saldo': 10000,
        'bono': 0,
        'montoPagar': 11200,
        'estado': 'aprobada',
        'marcas': ['aprobada_tarde'],
        'creadoEn': Timestamp.fromDate(now),
        'acreditadoEn': Timestamp.fromDate(now),
        'expiraEn': Timestamp.fromDate(now.add(const Duration(hours: 1))),
      });
      await db.collection('recargas').doc('r2').set({
        'conductorId': 'd1',
        'saldo': 20000,
        'montoPagar': 21600,
        'estado': 'pendiente',
        'creadoEn': Timestamp.fromDate(now.add(const Duration(hours: 1))),
      });
      await db.collection('recargas').doc('r3').set({
        'conductorId': 'd2',
        'saldo': 20000,
        'estado': 'pendiente',
        'creadoEn': Timestamp.fromDate(now),
      });

      final list = await serviceWith(
        (_, _) async => null,
      ).watchRecharges('d1').first;
      expect(list.map((r) => r.reference), ['r2', 'r1']);
      expect(list[0].status, RechargeStatus.pending);
      expect(list[0].inProgress, isTrue);
      expect(list[0].amountToPay, 21600);
      final approved = list[1];
      expect(approved.status, RechargeStatus.approved);
      expect(approved.inProgress, isFalse);
      expect(approved.balance, 10000);
      expect(approved.flags, ['aprobada_tarde']);
      expect(approved.createdAt, now);
    });

    test('cada estado del servidor', () async {
      const values = {
        'pendiente': RechargeStatus.pending,
        'aprobada': RechargeStatus.approved,
        'rechazada': RechargeStatus.rejected,
        'vencida': RechargeStatus.expired,
        'revisar': RechargeStatus.review,
      };
      for (final MapEntry(:key) in values.entries) {
        await db.collection('recargas').doc(key).set({
          'conductorId': 'd1',
          'estado': key,
          'creadoEn': Timestamp.fromDate(now),
        });
      }
      final byId = {
        for (final r in await serviceWith(
          (_, _) async => null,
        ).watchRecharges('d1').first)
          r.reference: r.status,
      };
      expect(byId, values);
    });

    test('del administrador: por revisar o con segundo pago o reversión, '
        'de todos los conductores', () async {
      Future<void> recharge(
        String id,
        String status, {
        List<String> flags = const [],
        int hour = 0,
      }) => db.collection('recargas').doc(id).set({
        'conductorId': 'd$id',
        'estado': status,
        'marcas': flags,
        'saldo': 10000,
        'creadoEn': Timestamp.fromDate(now.add(Duration(hours: hour))),
      });
      await recharge('1', 'revisar', flags: ['monto_distinto']);
      await recharge('2', 'aprobada', flags: ['segunda_transaccion'], hour: 2);
      await recharge('3', 'aprobada', flags: ['revertida'], hour: 1);
      // Las dos cosas a la vez: una sola vez en la lista.
      await recharge(
        '4',
        'revisar',
        flags: ['cuenta_eliminada', 'revertida'],
        hour: 3,
      );
      await recharge('5', 'aprobada', flags: ['aprobada_tarde']);
      await recharge('6', 'pendiente');
      await recharge('7', 'rechazada');

      final list = await serviceWith((_, _) async => null).watchFlagged().first;
      expect(list.map((r) => r.reference), ['4', '2', '3', '1']);
      expect(list.first.driverId, 'd4');
      expect(list.first.flags, ['cuenta_eliminada', 'revertida']);
    });
  });

  group('funciones invocables (RF-24, RF-47, RF-61)', () {
    test('cotizarRecargas: el desglose del servidor', () async {
      String? called;
      final quotes = await serviceWith((name, _) async {
        called = name;
        return {
          'recargas': [
            {'saldo': 2000, 'bono': 0, 'costo': 1000, 'montoPagar': 3000},
            {'saldo': 5000, 'bono': 0, 'costo': 1100, 'montoPagar': 6100},
            {'saldo': 10000, 'bono': 0, 'costo': 1200, 'montoPagar': 11200},
            {'saldo': 15000, 'bono': 0, 'costo': 1400, 'montoPagar': 16400},
            {'saldo': 20000, 'bono': 0, 'costo': 1600, 'montoPagar': 21600},
          ],
        };
      }).quote();
      expect(called, 'cotizarRecargas');
      expect(quotes.map((q) => q.balance), [2000, 5000, 10000, 15000, 20000]);
      expect(quotes.first.fee, 1000);
      expect(quotes.first.amountToPay, 3000);
    });

    test('crearRecarga: envía solo el saldo y devuelve el enlace', () async {
      final calls = <String, Map<String, Object?>>{};
      final url = await serviceWith((name, data) async {
        calls[name] = data;
        return {
          'referencia': 'r1',
          'url': 'https://checkout.wompi.co/p/?reference=r1',
          'saldo': 20000,
          'bono': 0,
          'montoPagar': 21600,
        };
      }).createRecharge(20000);
      expect(calls, {
        'crearRecarga': {'saldo': 20000},
      });
      expect(url, 'https://checkout.wompi.co/p/?reference=r1');
    });

    test('respuesta sin lo esperado: mensaje en español', () async {
      const unexpected =
          'El servidor respondió algo inesperado. Intenta de '
          'nuevo.';
      final missingUrl = serviceWith((_, _) async => {'referencia': 'r1'});
      final notMap = serviceWith((_, _) async => null);
      for (final call in [
        () => missingUrl.createRecharge(10000),
        () => notMap.createRecharge(10000),
        notMap.quote,
      ]) {
        await expectLater(
          call(),
          throwsA(
            isA<AppException>().having((e) => e.message, 'message', unexpected),
          ),
        );
      }
    });

    test('rechazo del servidor: su mensaje en español', () async {
      final service = serviceWith(
        (_, _) async => throw functionsError(
          'failed-precondition',
          message: 'Tu cuenta todavía no puede recargar saldo.',
          details: {'motivo': 'no_habilitado'},
        ),
      );
      await expectLater(
        service.createRecharge(10000),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            'Tu cuenta todavía no puede recargar saldo.',
          ),
        ),
      );
    });

    test('sin red: NoConnectionException', () async {
      final service = serviceWith(
        (_, _) async => throw functionsError('unavailable', message: 'x'),
      );
      await expectLater(service.quote(), throwsA(isA<NoConnectionException>()));
    });

    test(
      'error interno o respuesta rara: mensaje propio, no el técnico',
      () async {
        final internal = serviceWith(
          (_, _) async => throw functionsError('internal', message: 'INTERNAL'),
        );
        await expectLater(
          internal.createRecharge(10000),
          throwsA(
            isA<AppException>().having(
              (e) => e.message,
              'message',
              isNot(contains('INTERNAL')),
            ),
          ),
        );
        final odd = serviceWith((_, _) async => 'nada');
        await expectLater(odd.quote(), throwsA(isA<AppException>()));
      },
    );

    test(
      'ajustarSaldo: conductor, monto con signo, motivo y revisión',
      () async {
        final calls = <String, Map<String, Object?>>{};
        await serviceWith((name, data) async {
          calls[name] = data;
          return {'saldo': 0, 'monto': -2000};
        }).adjust(
          driverId: 'd1',
          amount: -5000,
          reason: '  Cobro repetido ',
          adjustmentId: 'a1',
          resolveReview: true,
        );
        expect(calls, {
          'ajustarSaldo': {
            'conductorId': 'd1',
            'monto': -5000,
            'motivo': 'Cobro repetido',
            'ajusteId': 'a1',
            'resolverRevision': true,
          },
        });
      },
    );

    test('ajustarSaldo: el rechazo del servidor llega en español', () async {
      final service = serviceWith(
        (_, _) async => throw functionsError(
          'permission-denied',
          message: 'Solo un administrador.',
        ),
      );
      await expectLater(
        service.adjust(
          driverId: 'd1',
          amount: 3000,
          reason: 'Error',
          adjustmentId: 'a1',
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            'Solo un administrador.',
          ),
        ),
      );
    });

    test('el servidor no responde a tiempo', () async {
      final service = serviceWith(
        (_, _) async => throw TimeoutException('lento'),
      );
      await expectLater(service.quote(), throwsA(isA<AppException>()));
    });
  });
}
