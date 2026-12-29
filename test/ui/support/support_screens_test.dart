import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/ui/support/widgets/faqs.dart';
import 'package:taxi_app/ui/support/widgets/help_screen.dart';
import 'package:taxi_app/ui/support/widgets/support_chat_screen.dart';

import '../../../testing/fakes/fake_user_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';

ChatMessage _message(String text, {bool support = false, DateTime? sentAt}) =>
    ChatMessage(
      id: text,
      senderId: support ? '' : 'u1',
      text: text,
      sentAt: sentAt,
    );

void main() {
  setUpAll(setupFirebaseForTests);

  late ScreenFakes fakes;
  setUp(() => fakes = ScreenFakes());

  test(
    'ayuda: activar la cuenta con el texto de las dos fases (002 RF-47)',
    () {
      final answer = driverFaqs
          .firstWhere(
            (f) => f.question == '¿Cómo activo mi cuenta de conductor?',
          )
          .answer;
      expect(
        answer,
        contains(
          'Después valida tu identidad: cuando un administrador la apruebe, '
          'podrás aceptar viajes.',
        ),
      );
      expect(answer, isNot(contains('recibir')));
    },
  );

  test(
    'ayuda: no recibir solicitudes no depende de la identidad (002 RF-47)',
    () {
      final answer = driverFaqs
          .firstWhere(
            (f) => f.question == '¿Qué hago si no recibo solicitudes?',
          )
          .answer;
      expect(
        answer,
        'Verifica que estés conectado, que el GPS esté activo y que tengas '
        'internet. Para aceptar solicitudes, tu identidad debe estar validada.',
      );
    },
  );

  for (final v in screenVariants) {
    testWidgets('ayuda: busca una pregunta $v', (tester) async {
      await fakes.pump(tester, const HelpScreen(isDriver: true), variant: v);
      await tester.enterText(find.byType(TextField), 'vehículo');
      await tester.pumpAndSettle();
      expect(find.text('¿Cómo acepto una solicitud de viaje?'), findsNothing);
      await tapText(tester, '¿Cómo actualizo los datos de mi vehículo?');
      expect(
        find.textContaining('Cuenta → Datos del conductor'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No encontramos esa pregunta.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chat: mensajes y reinicio por inactividad $v', (tester) async {
      await fakes.pump(
        tester,
        const SupportChatScreen(isDriver: false),
        variant: v,
        settle: false,
      );
      fakes.support.emit([]);
      await tester.pump();
      expect(find.textContaining('Bienvenido al soporte'), findsOneWidget);

      final old = DateTime.now().subtract(const Duration(minutes: 11));
      fakes.support.emit([
        _message('Perdí mi maleta', sentAt: old),
        _message('¿En qué viaje?', support: true, sentAt: old),
      ]);
      await tester.pump();
      await tester.pump();
      expect(find.text('Perdí mi maleta'), findsOneWidget);
      expect(find.text('Soporte'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      await tester.tap(find.text('Reiniciar conversación'));
      await tester.pumpAndSettle();
      expect(find.text('Perdí mi maleta'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('chat desde una notificación: nombre y rol del perfil', (
    tester,
  ) async {
    fakes.users.user = fakeAppUser(role: UserRole.driver);
    await fakes.pump(tester, const SupportChatScreen(), settle: false);
    fakes.support.emit([]);
    await tester.pump();
    expect(fakes.support.openScreens, 1);
    await tester.enterText(find.byType(TextField), 'Hola');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();
    expect(fakes.support.sent, [
      (text: 'Hola', name: 'Ana Pérez', isDriver: true),
    ]);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(fakes.support.openScreens, 0);
  });

  testWidgets('chat: si no se envía, el texto vuelve al cuadro', (
    tester,
  ) async {
    fakes.support.fail = true;
    await fakes.pump(
      tester,
      const SupportChatScreen(isDriver: false),
      settle: false,
    );
    fakes.support.emit([]);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Hola');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Hola'), findsOneWidget);
    expect(find.text('No se pudo completar'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('chat: si se corta la lectura avisa y se reintenta', (
    tester,
  ) async {
    await fakes.pump(
      tester,
      const SupportChatScreen(isDriver: false),
      settle: false,
    );
    fakes.support.breakConnection();
    await tester.pump();
    await tester.pump();
    expect(find.text('No pudimos abrir el chat'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    fakes.support.emit([_message('Hola', sentAt: DateTime.now())]);
    await tester.pump();
    await tester.pump();
    expect(find.text('Hola'), findsOneWidget);
  });
}
