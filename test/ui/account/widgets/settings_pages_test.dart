import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/domain/models/auth_cancelled_exception.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/notification_topic.dart';
import 'package:taxi_app/ui/account/widgets/delete_account_screen.dart';
import 'package:taxi_app/ui/account/widgets/notifications_screen.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';
import '../../../test_helpers/pump_screen.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  late ScreenFakes fakes;
  late FakeDriverStatusRepository status;
  setUp(() {
    fakes = ScreenFakes();
    status = FakeDriverStatusRepository();
  });

  Future<void> pumpDelete(
    WidgetTester tester, {
    ({Size size, double scale, bool dark}) variant = (
      size: const Size(390, 844),
      scale: 1.0,
      dark: false,
    ),
  }) => fakes.pump(
    tester,
    const DeleteAccountScreen(),
    variant: variant,
    providers: [Provider<DriverStatusRepository>.value(value: status)],
  );

  test('las claves guardadas en los teléfonos no cambian', () {
    expect(
      {for (final t in NotificationTopic.values) t.key},
      {
        'settings_noti_viajes',
        'settings_noti_chat',
        'settings_noti_sistema',
        'settings_noti_promos',
        'conductor_noti_solicitudes',
        'conductor_noti_chat',
        'conductor_noti_sistema',
      },
    );
  });

  for (final v in screenVariants) {
    testWidgets('notificaciones se acomoda y guarda $v', (tester) async {
      await fakes.pump(
        tester,
        const NotificationsScreen(isDriver: true),
        variant: v,
      );
      await tapText(tester, 'Nuevas solicitudes');
      expect(fakes.notifications.disabled, {NotificationTopic.driverRequests});
      expect(find.text('Viajes'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('eliminar cuenta se acomoda $v', (tester) async {
      status.status = const DriverStatus(balance: 5000);
      await pumpDelete(tester, variant: v);
      expect(find.text('Qué se conserva'), findsOneWidget);
      expect(
        find.text('Pierdes tu saldo para comisiones de \$5.000'),
        findsOneWidget,
      );
      await tapText(tester, 'Eliminar mi cuenta');
      expect(fakes.users.profileDeleted, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('sin permiso: lo pide antes de la prueba', (tester) async {
    fakes.notifications.permission = false;
    await fakes.pump(tester, const NotificationsScreen(isDriver: false));
    await tapText(tester, 'Enviar notificación de prueba');
    expect(fakes.notifications.testsSent, 0);
    await tapText(tester, 'Activar');
    expect(find.text('Notificaciones activadas'), findsOneWidget);
    await tapText(tester, 'Enviar notificación de prueba');
    expect(fakes.notifications.testsSent, 1);
  });

  testWidgets('eliminar sin saldo no habla de saldo', (tester) async {
    await pumpDelete(tester);
    expect(find.textContaining('Pierdes tu saldo'), findsNothing);
    expect(find.textContaining('membresía'), findsNothing);
  });

  Future<void> delete(WidgetTester tester) async {
    await pumpDelete(tester);
    await tester.enterText(find.byType(TextField), 'eliminar');
    await tapText(tester, 'Entiendo qué se borra y qué se conserva.');
    await tapText(tester, 'Eliminar mi cuenta');
  }

  testWidgets('eliminar: borra perfil y cuenta, y sale', (tester) async {
    await delete(tester);
    expect(find.textContaining('ruta /login'), findsOneWidget);
    expect(fakes.users.profileDeleted, isTrue);
    expect(fakes.auth.deleted, isTrue);
    expect(fakes.session.loggedOut, isTrue);
  });

  testWidgets('eliminar: si no confirma quién es, no se borra nada', (
    tester,
  ) async {
    fakes.auth.confirmResult = const Result.error(
      AuthCancelledException('google'),
    );
    await delete(tester);
    expect(find.text('Eliminar cuenta'), findsOneWidget);
    expect(fakes.users.profileDeleted, isFalse);
    expect(fakes.auth.deleted, isFalse);
  });

  testWidgets('eliminar: una cuenta suspendida ve el motivo', (tester) async {
    fakes.users.deleteResult = const Result.error(
      AppException('Tu cuenta está suspendida.'),
    );
    await delete(tester);
    expect(find.text('Tu cuenta está suspendida.'), findsOneWidget);
    expect(fakes.auth.deleted, isFalse);
  });
}
