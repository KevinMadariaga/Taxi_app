import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/notification_settings/notification_settings_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';

import '../../testing/fakes/fake_auth_repository.dart';
import '../../testing/fakes/fake_location_repository.dart';
import '../../testing/fakes/fake_notification_settings_repository.dart';
import '../../testing/fakes/fake_session_repository.dart';
import '../../testing/fakes/fake_support_chat_repository.dart';
import '../../testing/fakes/fake_user_repository.dart';

/// Teléfono chico con letra grande, teléfono y tablet, en claro y oscuro.
const screenVariants = [
  (size: Size(320, 568), scale: 1.6, dark: false),
  (size: Size(390, 844), scale: 1.0, dark: false),
  (size: Size(390, 844), scale: 1.0, dark: true),
  (size: Size(800, 1280), scale: 1.0, dark: true),
];

/// Repositorios en memoria de las pantallas que se abren desde Cuenta.
class ScreenFakes {
  final auth = FakeAuthRepository(currentUserId: 'u1');
  final users = FakeUserRepository();
  final session = FakeSessionRepository();
  final location = FakeLocationRepository();
  final notifications = FakeNotificationSettingsRepository();
  final support = FakeSupportChatRepository();

  /// Las rutas con nombre salen como "ruta /nombre {argumentos}".
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    ({Size size, double scale, bool dark}) variant = (
      size: const Size(390, 844),
      scale: 1.0,
      dark: false,
    ),
    bool settle = true,
    List<SingleChildWidget> providers = const [],
  }) async {
    tester.view.physicalSize = variant.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthRepository>.value(value: auth),
          Provider<UserRepository>.value(value: users),
          Provider<SessionRepository>.value(value: session),
          Provider<LocationRepository>.value(value: location),
          Provider<NotificationSettingsRepository>.value(value: notifications),
          Provider<SupportChatRepository>.value(value: support),
          // También los ven las pantallas que se abren encima.
          ...providers,
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            theme: variant.dark
                ? AppThemeConfig.darkTheme
                : AppThemeConfig.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(variant.scale)),
              child: child!,
            ),
            // Con una pantalla debajo, para que se pueda cerrar.
            home: const Scaffold(body: Text('anterior')),
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: Text('ruta ${settings.name} ${settings.arguments ?? ''}'),
              ),
            ),
          ),
        ),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}
