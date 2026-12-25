import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/admin_message/view_models/admin_message_view_model.dart';
import 'package:taxi_app/ui/admin_message/widgets/admin_message_screen.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../../../testing/fakes/fake_managed_user_repository.dart';
import '../../../testing/fakes/fake_promotions_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  late FakePromotionsRepository promotions;
  late FakeManagedUserRepository users;
  setUp(() {
    promotions = FakePromotionsRepository();
    users = FakeManagedUserRepository([
      fakeManagedDriver(),
      fakeManagedClient(),
      fakeManagedClient(
        id: 'c2',
        firstName: 'Beto',
        isRegistrationComplete: false,
      ),
      fakeManagedClient(id: 'c3', firstName: 'Carla', isDisabled: true),
    ]);
  });

  Future<void> show(
    WidgetTester tester, {
    ({Size size, double scale, bool dark})? variant,
  }) => ScreenFakes().pump(
    tester,
    const AdminMessageScreen(),
    variant: variant ?? screenVariants[1],
    providers: [
      Provider<PromotionsRepository>.value(value: promotions),
      Provider<ManagedUserRepository>.value(value: users),
    ],
  );

  Future<void> write(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).at(0), ' ¿Fiesta? ');
    await tester.enterText(find.byType(TextField).at(1), 'Vuelve con Ride.');
    // Al deslizar se cierra el teclado.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  // El título de la pantalla dice lo mismo.
  Future<void> tapSend(WidgetTester tester) async {
    final button = find.widgetWithText(AppButton, 'Enviar mensaje');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  for (final v in screenVariants) {
    testWidgets('elige usuarios y les envía el mensaje $v', (tester) async {
      await show(tester, variant: v);
      await tapSend(tester);
      expect(find.text('Escribe el título y el mensaje.'), findsOneWidget);
      await write(tester);

      await tapText(tester, 'Elegir usuarios');
      expect(find.textContaining('Carla'), findsNothing);
      // En el teléfono pequeño la lista queda más abajo.
      await tester.dragUntilVisible(
        find.text('Ana Pérez'),
        find.byType(ListView),
        const Offset(0, -100),
      );
      await tapText(tester, 'Ana Pérez');
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      // El filtro, no el usuario que dice lo mismo.
      final filter = find.widgetWithText(
        ChipSeleccion,
        'Registro sin terminar',
      );
      await tester.ensureVisible(filter);
      await tester.pumpAndSettle();
      await tester.tap(filter);
      await tester.pumpAndSettle();
      await tapText(tester, 'Marcar estos 1');
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Listo (2)');
      expect(find.text('Elegidos: 2'), findsOneWidget);

      promotions.reached = 1;
      await tapSend(tester);
      expect(find.textContaining('Le llegará a 2 usuarios.'), findsOneWidget);
      await tapText(tester, 'Enviar');
      expect(promotions.messages.single.title, '¿Fiesta?');
      expect(promotions.messages.single.audience, isNull);
      expect(promotions.messages.single.userIds, ['c1', 'c2']);
      expect(find.textContaining('Enviado a 1 de 2.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('a un grupo: confirma antes; si falla, conserva lo escrito', (
    tester,
  ) async {
    await show(tester);
    await write(tester);
    await tapText(tester, 'Conductores');
    await tapSend(tester);
    expect(find.textContaining('todos los conductores'), findsOneWidget);
    await tapText(tester, 'Cancelar');
    expect(promotions.messages, isEmpty);

    promotions.fail = true;
    await tapSend(tester);
    await tapText(tester, 'Enviar');
    expect(find.text('No se pudo enviar.'), findsOneWidget);
    expect(find.text('Vuelve con Ride.'), findsOneWidget);

    promotions.fail = false;
    await tapSend(tester);
    await tapText(tester, 'Enviar');
    expect(promotions.messages.single.audience, PromotionAudience.drivers);
    expect(promotions.messages.single.userIds, isEmpty);
    await tester.pump(const Duration(seconds: 5));
  });

  test('sin elegidos no se envía, y nunca pasa del máximo', () async {
    final vm = AdminMessageViewModel(
      promotions: promotions,
      users: FakeManagedUserRepository([
        for (var i = 0; i < 510; i++) fakeManagedClient(id: 'c$i'),
      ]),
    )..setAudience(null);
    expect(vm.missing('a', 'b'), 'Elige al menos un usuario.');
    await vm.loadUsers.execute();
    vm.toggleListed();
    expect(vm.chosenCount, AdminMessageViewModel.maxChosen);
    expect(vm.missing('a', 'b'), isNull);
    vm.dispose();
  });
}
