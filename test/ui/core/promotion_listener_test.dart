import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/core/widgets/promotion_listener.dart';
import 'package:taxi_app/ui/core/widgets/promotion_popup.dart';

import '../../../testing/fakes/fake_promotions_repository.dart';

Promotion _promo(String id) => Promotion(
  id: id,
  title: 'Viaja con 20% menos',
  body: 'Este fin de semana todos los viajes tienen descuento.',
  imageUrl: '',
  audience: PromotionAudience.everyone,
);

FakePromotionsRepository _repo() => FakePromotionsRepository(
  promotions: [
    _promo('p1'),
    Promotion(
      id: 'p2',
      title: 'Vencida',
      body: 'Texto',
      imageUrl: '',
      audience: PromotionAudience.drivers,
      expiresAt: DateTime(2020),
    ),
  ],
);

Widget _home(FakePromotionsRepository repo, {ValueNotifier<bool>? enabled}) =>
    Provider<PromotionsRepository>.value(
      value: repo,
      child: MaterialApp(
        home: Scaffold(
          body: PromotionListener(
            audience: PromotionAudience.clients,
            enabled: enabled ?? ValueNotifier(true),
          ),
        ),
      ),
    );

Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 1200.0]) {
    testWidgets('ventana de promoción sin desbordes a ${width.toInt()} px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: PromotionPopup(promo: _promo('p1'))),
      );
      expect(find.text('Viaja con 20% menos'), findsOneWidget);
      expect(find.byTooltip('Cerrar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('sale sola en el inicio una sola vez, sin tocar nada', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _repo();

    await tester.pumpWidget(_home(repo));
    await _settle(tester);
    expect(find.text('Viaja con 20% menos'), findsOneWidget);
    expect(repo.seen, contains('p1'));
    expect(
      tester.getRect(find.byTooltip('Cerrar')).bottom,
      lessThanOrEqualTo(844),
      reason: 'la X entra en un teléfono sin desplazar',
    );

    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();

    // Volver a entrar al inicio: ya no se repite (la otra está vencida).
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_home(repo));
    await _settle(tester);
    expect(find.text('Viaja con 20% menos'), findsNothing);
  });

  testWidgets('sale sola, llega el tap de la misma promo y no se duplica', (
    tester,
  ) async {
    final repo = _repo();
    await tester.pumpWidget(_home(repo));
    await _settle(tester);
    expect(find.text('Viaja con 20% menos'), findsOneWidget);
    // Mientras está abierta el usuario toca la notificación.
    repo.request('p1');
    await tester.pump();

    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await _settle(tester);
    expect(
      find.text('Viaja con 20% menos'),
      findsNothing,
      reason: 'no vuelve a abrirse por el tap',
    );
    expect(repo.requested.value, isNull, reason: 'el pedido se consumió');
  });

  testWidgets('tocar la notificación de una que ya salió no la repite', (
    tester,
  ) async {
    final repo = _repo()..seen.add('p1');
    await tester.pumpWidget(_home(repo));
    await _settle(tester);

    // Desde la notificación: ya salió sola antes → no se repite.
    repo.request('p1');
    await _settle(tester);
    expect(find.text('Viaja con 20% menos'), findsNothing);

    // Desde la campana: el usuario la pide → sí se abre.
    repo.request('p1', forced: true);
    await _settle(tester);
    expect(find.text('Viaja con 20% menos'), findsOneWidget);
  });

  testWidgets('pedida y ya borrada: avisa que no está disponible', (
    tester,
  ) async {
    final repo = _repo()..seen.add('p1');
    await tester.pumpWidget(_home(repo));
    await _settle(tester);
    repo.request('borrada', forced: true);
    await _settle(tester);
    expect(find.text('Esta promoción ya no está disponible.'), findsOneWidget);
  });

  testWidgets('espera a que termine el recorrido introductorio', (
    tester,
  ) async {
    final enabled = ValueNotifier(false);
    await tester.pumpWidget(_home(_repo(), enabled: enabled));
    await tester.pump(const Duration(seconds: 2));
    expect(
      find.text('Viaja con 20% menos'),
      findsNothing,
      reason: 'el recorrido sigue en pantalla',
    );

    enabled.value = true; // el inicio terminó bienvenida y recorrido
    await _settle(tester);
    expect(find.text('Viaja con 20% menos'), findsOneWidget);
  });
}
