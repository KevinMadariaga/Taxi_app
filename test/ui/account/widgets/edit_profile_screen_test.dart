import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/use_cases/update_profile_use_case.dart';
import 'package:taxi_app/ui/account/widgets/edit_profile_screen.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';

const _profile = AccountProfile(
  driver: DriverProfile(id: 'u1'),
  firstName: 'Ana',
  lastName: 'Pérez',
  phone: '3001234567',
);

void main() {
  late FakeTripRequestRepository requests;

  Future<void> pump(
    WidgetTester tester, {
    DriverStatus status = DriverStatus.empty,
    CommissionProgram program = CommissionProgram.none,
    bool isDriver = true,
    Result<String?> clientTrip = const Result.ok(null),
    Size size = const Size(390, 844),
    ThemeData Function()? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = FakeAuthRepository(currentUserId: 'u1');
    final users = FakeUserRepository();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<DriverStatusRepository>.value(
            value: FakeDriverStatusRepository(status: status, program: program),
          ),
          Provider<TripRequestRepository>.value(
            value: requests = FakeTripRequestRepository()
              ..activeResult = clientTrip,
          ),
          Provider(
            create: (_) => UpdateProfileUseCase(
              auth: auth,
              users: users,
              session: FakeSessionRepository(),
            ),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            theme: (theme ?? () => AppThemeConfig.lightTheme)(),
            home: EditProfileScreen(
              key: UniqueKey(),
              userId: 'u1',
              profile: _profile,
              isDriver: isDriver,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapChangePhoto(WidgetTester tester) async {
    await tester.tap(find.text('Cambiar foto'));
    await tester.pumpAndSettle();
  }

  const warningTitle = '¿Cambiar tu foto de perfil?';

  testWidgets('fase previa: el aviso dice que no podrá aceptar (002 RF-25, '
      'RF-47, CA-27)', (tester) async {
    await pump(
      tester,
      status: const DriverStatus(identity: IdentityState.verified),
    );
    await tapChangePhoto(tester);
    expect(find.text(warningTitle), findsOneWidget);
    expect(
      find.text(
        'Si cambias tu foto, no podrás aceptar solicitudes hasta que un '
        'administrador apruebe la nueva y valide tu identidad otra vez. Te '
        'seguirán llegando mientras tanto.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        RegExp(r'recibir|membres|comisi|saldo|pago', caseSensitive: false),
      ),
      findsNothing,
    );
  });

  testWidgets('validado: avisa antes y desistir no cambia la foto', (
    tester,
  ) async {
    await pump(
      tester,
      status: const DriverStatus(identity: IdentityState.verified),
      program: CommissionProgram(startsAt: DateTime(2026, 12, 1)),
    );
    await tapChangePhoto(tester);

    expect(find.text(warningTitle), findsOneWidget);
    expect(
      find.textContaining('dejarás de recibir solicitudes'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text(warningTitle), findsNothing);
    // No se abrió el selector de la foto.
    expect(find.text('Tomar foto'), findsNothing);
  });

  testWidgets('validado: continuar abre el selector de la foto', (
    tester,
  ) async {
    await pump(
      tester,
      status: const DriverStatus(identity: IdentityState.verified),
    );
    await tapChangePhoto(tester);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Tomar foto'), findsOneWidget);
  });

  group('cliente (004 RF-22, RF-24)', () {
    testWidgets('validado: avisa con su texto y desistir no cambia nada', (
      tester,
    ) async {
      await pump(
        tester,
        isDriver: false,
        status: const DriverStatus(identity: IdentityState.verified),
      );
      await tapChangePhoto(tester);
      expect(find.text(warningTitle), findsOneWidget);
      expect(
        find.text(
          'Si cambias tu foto, no podrás pedir viajes hasta que un '
          'administrador apruebe la nueva y valide tu identidad otra vez.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('solicitudes'), findsNothing);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text(warningTitle), findsNothing);
      expect(find.text('Tomar foto'), findsNothing);

      await tapChangePhoto(tester);
      await tester.tap(find.text('Cambiar foto').last);
      await tester.pumpAndSettle();
      expect(find.text('Tomar foto'), findsOneWidget);
    });

    testWidgets('con un viaje en curso no puede cambiarla y dice por qué', (
      tester,
    ) async {
      await pump(
        tester,
        isDriver: false,
        status: const DriverStatus(identity: IdentityState.verified),
        clientTrip: const Result.ok('s1'),
      );
      expect(requests.calls, contains('en curso'));
      expect(
        find.text(
          'No puedes cambiar tu foto durante un viaje. Podrás hacerlo cuando '
          'termine.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cambiar foto'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text(warningTitle), findsNothing);
    });

    testWidgets('una búsqueda abierta no lo impide (solo cuenta el viaje con '
        'conductor)', (tester) async {
      await pump(tester, isDriver: false);
      expect(requests.calls, ['en curso']);
      await tapChangePhoto(tester);
      expect(find.text('Tomar foto'), findsOneWidget);
    });

    testWidgets('en revisión no puede cambiarla', (tester) async {
      await pump(
        tester,
        isDriver: false,
        status: const DriverStatus(identity: IdentityState.inReview),
      );
      expect(
        find.text('No puedes cambiar tu foto mientras revisamos tu identidad.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('cliente sin estado de conductor: sin aviso', (tester) async {
    await pump(tester, isDriver: false);
    await tapChangePhoto(tester);
    expect(find.text(warningTitle), findsNothing);
    expect(find.text('Tomar foto'), findsOneWidget);
  });

  testWidgets('en carrera no se puede elegir foto y dice por qué', (
    tester,
  ) async {
    await pump(
      tester,
      status: const DriverStatus(
        identity: IdentityState.verified,
        activeTrip: ActiveTrip(id: 's1'),
      ),
    );
    expect(
      find.text(
        'No puedes cambiar tu foto durante una carrera. Podrás hacerlo '
        'cuando termine.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cambiar foto'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text(warningTitle), findsNothing);
    expect(find.text('Tomar foto'), findsNothing);
  });

  testWidgets('una carrera ya terminada sin cobrar no bloquea la foto', (
    tester,
  ) async {
    await pump(
      tester,
      isDriver: false,
      status: const DriverStatus(activeTrip: ActiveTrip(id: 's1', failures: 1)),
    );
    await tapChangePhoto(tester);
    expect(find.text('Tomar foto'), findsOneWidget);
  });

  testWidgets('con un envío en revisión no se puede elegir foto', (
    tester,
  ) async {
    await pump(
      tester,
      status: const DriverStatus(identity: IdentityState.inReview),
    );
    expect(
      find.text('No puedes cambiar tu foto mientras revisamos tu identidad.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cambiar foto'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Tomar foto'), findsNothing);
  });

  for (final (mode, theme) in [
    ('claro', () => AppThemeConfig.lightTheme),
    ('oscuro', () => AppThemeConfig.darkTheme),
  ]) {
    for (final size in const [Size(320, 568), Size(800, 1280)]) {
      testWidgets(
        'aviso y bloqueo $mode ${size.width.toInt()}px sin desbordes',
        (tester) async {
          await pump(
            tester,
            size: size,
            theme: theme,
            status: const DriverStatus(identity: IdentityState.inReview),
          );
          expect(tester.takeException(), isNull);
          await pump(
            tester,
            size: size,
            theme: theme,
            status: const DriverStatus(identity: IdentityState.verified),
          );
          await tapChangePhoto(tester);
          expect(find.text(warningTitle), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
