import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/core/theme/theme_controller.dart';
import 'package:taxi_app/data/repositories/app_info/app_info_repository.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/notification_settings/notification_settings_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/domain/use_cases/update_profile_use_case.dart';
import 'package:taxi_app/ui/account/widgets/account_options.dart';
import 'package:taxi_app/ui/account/widgets/account_screen.dart';
import 'package:taxi_app/ui/account/widgets/identity_card.dart';
import 'package:taxi_app/ui/core/widgets/verified_badge.dart';
import 'package:taxi_app/ui/driver_registration/widgets/driver_registration_screen.dart';
import 'package:taxi_app/ui/vehicles/widgets/vehicles_screen.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_app_info_repository.dart';
import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_notification_settings_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

const _driver = AccountProfile(
  firstName: 'Ana',
  lastName: 'Pérez',
  phone: '3001234567',
  driver: DriverProfile(
    id: 'u1',
    plate: 'ABC123',
    vehicleType: 'carro',
    vehiclePhotoUrl: 'https://v/f',
    vehicleModel: 'Chevrolet Spark',
    vehicleColor: 'Blanco',
    rating: 4.9,
    ratingCount: 85,
  ),
  vehicles: [Vehicle(type: 'carro', plate: 'ABC123')],
);

const _clientWithPhoto = AccountProfile(
  firstName: 'Ana',
  photoUrl: 'https://example.com/ana.jpg',
  driver: DriverProfile(id: 'u1'),
);

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeUserRepository users;
  late FakeSessionRepository session;
  late FakeDriverStatusRepository status;
  setUp(() {
    users = FakeUserRepository();
    session = FakeSessionRepository();
    status = FakeDriverStatusRepository(
      status: const DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        balance: 9400,
        firstTripPending: false,
      ),
      program: CommissionProgram(startsAt: DateTime(2026, 12, 1)),
    );
  });

  Future<void> pump(
    WidgetTester tester, {
    bool isDriver = false,
    Size size = const Size(360, 640),
    double textScale = 1,
    ThemeData Function()? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = FakeAuthRepository(currentUserId: 'u1');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeController()),
          Provider<AuthRepository>.value(value: auth),
          Provider<UserRepository>.value(value: users),
          Provider<DriverStatusRepository>.value(value: status),
          Provider<SessionRepository>.value(value: session),
          Provider<TripRepository>.value(
            value: FakeTripRepository()..completed = 12,
          ),
          Provider<TripRequestRepository>.value(
            value: FakeTripRequestRepository(),
          ),
          Provider<LocationRepository>.value(value: FakeLocationRepository()),
          Provider<NotificationSettingsRepository>.value(
            value: FakeNotificationSettingsRepository(),
          ),
          Provider<AppInfoRepository>.value(value: FakeAppInfoRepository()),
          Provider(
            create: (_) => UpdateProfileUseCase(
              auth: auth,
              users: users,
              session: session,
            ),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            theme: (theme ?? () => AppThemeConfig.lightTheme)(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: AccountScreen(isDriver: isDriver),
            onGenerateRoute: (settings) => MaterialPageRoute(
              builder: (_) => Scaffold(body: Text('ruta ${settings.name}')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String option) async {
    await tester.ensureVisible(find.text(option));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option));
    await tester.pumpAndSettle();
  }

  for (final (mode, theme) in [
    ('claro', () => AppThemeConfig.lightTheme),
    ('oscuro', () => AppThemeConfig.darkTheme),
  ]) {
    for (final (size, scale) in const [
      (Size(320, 568), 1.6),
      (Size(390, 844), 1.0),
      (Size(800, 1280), 1.0),
    ]) {
      for (final isDriver in [false, true]) {
        testWidgets(
          '${isDriver ? 'conductor' : 'cliente'} $mode ${size.width.toInt()}px: '
          'sus pantallas no se desbordan',
          (tester) async {
            if (isDriver) users.account = _driver;
            await pump(
              tester,
              isDriver: isDriver,
              size: size,
              textScale: scale,
              theme: theme,
            );
            expect(find.text('Mi perfil'), findsNothing);
            expect(find.text('Ana Pérez'), findsOneWidget);
            expect(find.text('Ride · Versión 1.0.13'), findsOneWidget);
            expect(
              find.text(isDriver ? 'Volver a ser cliente' : 'Ser conductor'),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);

            await open(tester, 'Ajustes');
            for (final option in [
              'Notificaciones',
              'Apariencia',
              'Documentos legales',
              'Cerrar sesión',
              'Eliminar cuenta',
            ]) {
              expect(find.text(option), findsOneWidget);
            }
            await open(tester, 'Documentos legales');
            expect(find.text('Términos y condiciones'), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.pageBack();
            await tester.pumpAndSettle();
            await tester.pageBack();
            await tester.pumpAndSettle();

            if (isDriver) {
              await open(tester, 'Datos del conductor');
              expect(find.text('Vehículo'), findsOneWidget);
              expect(tester.takeException(), isNull);
              await tester.pageBack();
              await tester.pumpAndSettle();
            }

            await open(tester, 'Información del perfil');
            // Solo datos de la persona; los vehículos tienen su pantalla.
            expect(find.text('Datos personales'.toUpperCase()), findsOneWidget);
            expect(find.text('VEHÍCULOS'), findsNothing);
            expect(find.text('ABC123'), findsNothing);
            expect(find.text('3001234567'), findsOneWidget);
            await open(tester, 'Editar datos');
            expect(find.text('Guardar cambios'), findsOneWidget);
            expect(find.text('VEHÍCULO'), findsNothing);
            expect(find.text('ABC123'), findsNothing);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  for (final isDriver in [false, true]) {
    testWidgets('${isDriver ? 'conductor' : 'cliente'}: fila "Validar '
        'identidad" con sus cinco estados (004 RF-9, RF-25)', (tester) async {
      for (final (state, label) in [
        (IdentityState.unverified, 'Sin validar'),
        (IdentityState.inReview, 'En revisión'),
        (IdentityState.rejected, 'Por corregir'),
        (IdentityState.blocked, 'Bloqueada'),
        (IdentityState.verified, 'Validada'),
      ]) {
        status.status = DriverStatus(identity: state);
        await pump(tester, isDriver: isDriver);
        if (isDriver) await open(tester, 'Datos del conductor');
        // Al cliente ya validado le queda solo la insignia.
        if (!isDriver && state == IdentityState.verified) {
          expect(find.text('Validar identidad'), findsNothing);
          await tester.pumpWidget(const SizedBox());
          continue;
        }
        expect(find.text('Validar identidad'), findsOneWidget);
        expect(find.text(label), findsOneWidget, reason: '$state');
        await tester.pumpWidget(const SizedBox());
      }
      status.status = const DriverStatus();
      await pump(tester, isDriver: isDriver);
      if (isDriver) await open(tester, 'Datos del conductor');
      await open(tester, 'Validar identidad');
      expect(find.text('ruta ${RutasApp.validarIdentidad}'), findsOneWidget);
    });
  }

  testWidgets('la insignia sale solo con la identidad validada', (
    tester,
  ) async {
    status.status = const DriverStatus();
    await pump(tester);
    expect(find.byType(VerifiedBadge), findsNothing);
    status.emit(const DriverStatus(identity: IdentityState.verified));
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedBadge), findsOneWidget);
  });

  testWidgets('"Ser conductor" validado: directo al registro', (tester) async {
    status.status = const DriverStatus(identity: IdentityState.verified);
    await pump(tester);
    await open(tester, 'Ser conductor');
    expect(find.byType(DriverRegistrationScreen), findsOneWidget);
  });

  testWidgets('"Ser conductor" sin validar: primero las fotos; al enviarlas '
      'sigue el registro', (tester) async {
    status.status = const DriverStatus();
    await pump(tester);
    await open(tester, 'Ser conductor');
    expect(find.text('ruta ${RutasApp.validarIdentidad}'), findsOneWidget);

    // Vuelve sin enviarlas: se queda en Cuenta.
    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();
    expect(find.byType(DriverRegistrationScreen), findsNothing);
    expect(find.text('Ser conductor'), findsOneWidget);

    await open(tester, 'Ser conductor');
    status.emit(const DriverStatus(identity: IdentityState.inReview));
    await tester.pump();
    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();
    expect(find.byType(DriverRegistrationScreen), findsOneWidget);
  });

  testWidgets('cliente que ya es conductor: sin nada del registro', (
    tester,
  ) async {
    users.account = _driver;
    status.status = const DriverStatus(identity: IdentityState.verified);
    await pump(tester);
    expect(find.byType(IdentityCard), findsNothing);
    expect(find.text('Modo conductor'), findsOneWidget);
    expect(find.text('Registro de conductor'), findsNothing);
    expect(find.text('Envía tu registro de conductor'), findsNothing);
  });

  testWidgets('registro rechazado con placa y foto: el cliente ve el motivo', (
    tester,
  ) async {
    users.account = _driver;
    status.status = const DriverStatus(
      identity: IdentityState.verified,
      registration: DriverRegistration(
        rejection: IdentityRejection(byPhotos: false, reason: 'Placa borrosa'),
      ),
    );
    await pump(tester);
    expect(find.text('Modo conductor'), findsOneWidget);
    expect(find.text('Corrige tu registro: Placa borrosa'), findsOneWidget);
  });

  testWidgets('registro rechazado y sin validar: abre el registro, no las '
      'fotos', (tester) async {
    status.status = const DriverStatus(
      registration: DriverRegistration(
        rejection: IdentityRejection(byPhotos: false, reason: 'Otro modelo'),
      ),
    );
    await pump(tester);
    await open(tester, 'Ser conductor');
    expect(find.byType(DriverRegistrationScreen), findsOneWidget);
  });

  testWidgets('el globo baja hasta el cuadro aunque Cuenta ya esté abierta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget page({required bool reveal}) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 900),
              IdentityCard(
                identity: IdentityState.unverified,
                onTap: () {},
                reveal: reveal,
              ),
              const SizedBox(height: 900),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(page(reveal: false));
    expect(find.byType(IdentityCard).hitTestable(), findsNothing);
    await tester.pumpWidget(page(reveal: true));
    await tester.pumpAndSettle();
    expect(find.byType(IdentityCard).hitTestable(), findsOneWidget);
  });

  testWidgets('el cambio de modo va debajo de Ajustes', (tester) async {
    users.account = _driver;
    for (final (isDriver, label) in [
      (true, 'Volver a ser cliente'),
      (false, 'Modo conductor'),
    ]) {
      await pump(tester, isDriver: isDriver);
      expect(
        tester.getTopLeft(find.text(label)).dy,
        greaterThan(tester.getBottomLeft(find.text('Ajustes')).dy),
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('cliente validado: retira la autorización desde Ajustes', (
    tester,
  ) async {
    await pump(tester);
    await open(tester, 'Ajustes');
    await open(tester, 'Autorización de fotos');
    expect(find.text('ruta ${RutasApp.validarIdentidad}'), findsOneWidget);
  });

  testWidgets('datos de cobro: en Datos del conductor y no en el perfil', (
    tester,
  ) async {
    users.account = _driver;
    await pump(tester, isDriver: true, size: const Size(320, 568));
    await open(tester, 'Información del perfil');
    expect(find.text('DATOS DE COBRO'), findsNothing);
    await open(tester, 'Editar datos');
    expect(find.text('Nequi'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await open(tester, 'Datos del conductor');
    expect(find.text('Sin registrar'), findsOneWidget);
    await open(tester, 'Datos de cobro');
    await tester.enterText(find.byType(TextField).first, '3001112233');
    users.updateProfileResult = Result.error(Exception('unavailable'));
    await open(tester, 'Guardar cambios');
    expect(find.text('No se pudo guardar'), findsOneWidget);

    users
      ..updateProfileResult = const Result.ok(null)
      ..account = _driver.copyWith(
        payments: const PaymentAccounts(nequi: '3001112233'),
      );
    await open(tester, 'Guardar cambios');
    expect(users.savedPayments?.nequi, '3001112233');
    expect(users.profileChanges, isEmpty);
    expect(find.text('Nequi 3001112233'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('conductor: cuenta lo que tiene por hacer', (tester) async {
    users.account = _driver;
    status.status = const DriverStatus();
    await pump(tester, isDriver: true);
    expect(find.textContaining('2 pendientes'), findsOneWidget);
    status.emit(
      const DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        cardInUse: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('pendiente'), findsNothing);
  });

  testWidgets('cliente sin validar: sin "Pendiente de aprobación"', (
    tester,
  ) async {
    users.account = _clientWithPhoto;
    status.status = const DriverStatus();
    await pump(tester);
    expect(find.text('Pendiente de aprobación'), findsNothing);
  });

  testWidgets('cliente: viajes completados, sin saldo ni membresía', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('12'), findsOneWidget);
    expect(find.textContaining('Membresía'), findsNothing);
    expect(find.text('Mis comisiones'), findsNothing);
  });

  testWidgets('conductor: viajes, calificación, saldo y vehículo', (
    tester,
  ) async {
    users.account = _driver;
    await pump(tester, isDriver: true);
    expect(find.text('Conductor'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('4.9'), findsOneWidget);
    expect(find.text('Mis comisiones'), findsOneWidget);
    expect(find.text('\$9.400'), findsOneWidget);
    expect(find.textContaining('Membresía'), findsNothing);
    expect(find.text('Vehículo'), findsNothing);
    await open(tester, 'Datos del conductor');
    expect(
      find.text('Carro · Chevrolet Spark · Blanco · ABC123'),
      findsOneWidget,
    );
  });

  testWidgets('Mis comisiones abre su pantalla y avisa si falta saldo', (
    tester,
  ) async {
    users.account = _driver;
    status.status = const DriverStatus(
      identity: IdentityState.verified,
      isActivated: true,
      balance: 1500,
      firstTripPending: false,
    );
    await pump(
      tester,
      isDriver: true,
      size: const Size(320, 568),
      textScale: 1.6,
    );
    expect(
      find.text('Abona a tus comisiones para aceptar nuevas solicitudes'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await open(tester, 'Mis comisiones');
    expect(find.text('ruta ${RutasApp.saldoConductor}'), findsOneWidget);
  });

  group('fase previa (001 RF-70, CA-46)', () {
    setUp(() {
      users.account = _driver;
      status
        ..program = CommissionProgram.none
        ..status = const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 0,
          firstTripPending: false,
        );
    });

    void expectNoWallet() {
      expect(find.textContaining('saldo'), findsNothing);
      expect(find.textContaining('Abona'), findsNothing);
      expect(find.textContaining('comisi'), findsNothing);
    }

    testWidgets('sin "Mis comisiones" ni su aviso', (tester) async {
      await pump(tester, isDriver: true);
      expect(find.text('Conductor'), findsOneWidget);
      expectNoWallet();
    });

    testWidgets('al activar la comisión aparece sin reiniciar', (tester) async {
      await pump(tester, isDriver: true);
      expectNoWallet();
      status.emitProgram(CommissionProgram(startsAt: DateTime(2026, 12, 1)));
      await tester.pumpAndSettle();
      expect(find.text('Mis comisiones'), findsOneWidget);
      expect(
        find.text('Abona a tus comisiones para aceptar nuevas solicitudes'),
        findsOneWidget,
      );
    });

    testWidgets('grupo de prueba: desde su fecha, sin reiniciar', (
      tester,
    ) async {
      status.status = DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        firstTripPending: false,
        testerSince: DateTime.now().add(const Duration(milliseconds: 300)),
      );
      await pump(tester, isDriver: true);
      expectNoWallet();
      // El reloj de verdad pasa la fecha; el temporizador, el de la prueba.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Mis comisiones'), findsOneWidget);
    });

    testWidgets('grupo de prueba con la fecha ya pasada: lo ve', (
      tester,
    ) async {
      status.status = DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        firstTripPending: false,
        testerSince: DateTime(2026, 12, 1),
      );
      await pump(tester, isDriver: true);
      expect(find.text('Mis comisiones'), findsOneWidget);
    });
  });

  testWidgets('rechazado por el vehículo, en modo cliente: ve el motivo', (
    tester,
  ) async {
    // Sin la foto que borró el rechazo (004, respuesta 33).
    users.account = const AccountProfile(
      driver: DriverProfile(id: 'u1', name: 'Ana', plate: 'ABC123'),
      firstName: 'Ana',
    );
    status.status = const DriverStatus(
      identity: IdentityState.verified,
      registration: DriverRegistration(
        rejection: IdentityRejection(
          byPhotos: false,
          reason: 'La foto es de otro modelo',
        ),
      ),
    );
    await pump(tester);
    expect(find.textContaining('La foto es de otro modelo'), findsOneWidget);
    expect(find.text('Ser conductor'), findsOneWidget);
  });

  group('"Mis comisiones" con validado y aprobado (004 RF-19, CA-27)', () {
    setUp(() => users.account = _driver);

    for (final (name, value) in const [
      (
        'validado sin aprobación',
        DriverStatus(identity: IdentityState.verified, balance: 9400),
      ),
      ('aprobado sin validar', DriverStatus(isActivated: true, balance: 9400)),
    ]) {
      testWidgets('$name: no aparece', (tester) async {
        status.status = value;
        await pump(tester, isDriver: true);
        expect(find.text('Mis comisiones'), findsNothing);
      });
    }

    testWidgets('con la tarjeta en revisión sigue visible', (tester) async {
      status.status = const DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        balance: 9400,
        cards: {'carro': VehicleCard(type: 'carro', state: CardState.inReview)},
      );
      await pump(tester, isDriver: true);
      expect(find.text('Mis comisiones'), findsOneWidget);
    });
  });

  group('registro y tarjeta de propiedad (004 RF-25, RF-41)', () {
    setUp(() => users.account = _driver);

    testWidgets('la fila del registro con sus cuatro estados (CA-30)', (
      tester,
    ) async {
      for (final (value, label) in const [
        (DriverStatus(identity: IdentityState.verified), 'Por enviar'),
        (
          DriverStatus(
            identity: IdentityState.verified,
            registration: DriverRegistration(pending: true),
          ),
          'En revisión',
        ),
        (
          DriverStatus(
            identity: IdentityState.verified,
            registration: DriverRegistration(
              rejection: IdentityRejection(byPhotos: false, reason: 'Placa'),
            ),
          ),
          'Por corregir',
        ),
        (
          DriverStatus(identity: IdentityState.verified, isActivated: true),
          'Aprobado',
        ),
      ]) {
        status.status = value;
        await pump(tester, isDriver: true);
        await open(tester, 'Datos del conductor');
        expect(find.text('Registro de conductor'), findsOneWidget);
        expect(find.text(label), findsOneWidget, reason: label);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('validado sin registro: el aviso y "Enviar registro"', (
      tester,
    ) async {
      status.status = const DriverStatus(identity: IdentityState.verified);
      await pump(tester, isDriver: true);
      expect(find.text('Envía tu registro de conductor'), findsOneWidget);
      expect(find.text('Enviar registro'), findsOneWidget);
      await open(tester, 'Datos del conductor');
      // Sin aprobación no hay tarjeta suelta que subir.
      expect(find.text('Tarjeta de propiedad'), findsNothing);
    });

    testWidgets('enviado antes de validarse: en revisión y sin reenviar', (
      tester,
    ) async {
      status.status = DriverStatus(
        identity: IdentityState.inReview,
        registration: DriverRegistration(submittedAt: DateTime(2026, 12, 22)),
      );
      await pump(tester, isDriver: true);
      expect(
        find.text('Tu registro de conductor está en revisión'),
        findsOneWidget,
      );
      expect(find.text('Envía tu registro de conductor'), findsNothing);
      await open(tester, 'Datos del conductor');
      expect(find.text('Por enviar'), findsNothing);
      final row = find.ancestor(
        of: find.text('Registro de conductor'),
        matching: find.byType(AccountOption),
      );
      expect(tester.widget<AccountOption>(row).onTap, isNull);
    });

    testWidgets('enviado con la identidad bloqueada: a soporte, sin reenviar', (
      tester,
    ) async {
      status.status = DriverStatus(
        identity: IdentityState.blocked,
        registration: DriverRegistration(submittedAt: DateTime(2026, 12, 22)),
      );
      await pump(tester, isDriver: true);
      expect(find.text('Por enviar'), findsNothing);
      expect(find.text('Envía tu registro de conductor'), findsNothing);
      expect(
        find.text('Tu registro de conductor está en revisión'),
        findsNothing,
      );
      await open(tester, 'Datos del conductor');
      expect(
        find.text('Validación bloqueada · Escribe a soporte'),
        findsOneWidget,
      );
      await open(tester, 'Registro de conductor');
      expect(find.text('ruta ${RutasApp.soporteChat}'), findsOneWidget);
    });

    testWidgets('rechazado y después la identidad bloqueada: a soporte '
        '(respuesta 30)', (tester) async {
      status.status = const DriverStatus(
        identity: IdentityState.blocked,
        registration: DriverRegistration(
          rejection: IdentityRejection(byPhotos: false, reason: 'Placa'),
        ),
      );
      await pump(tester, isDriver: true);
      expect(find.text('Por corregir'), findsNothing);
      expect(find.text('Revisa tu registro de conductor'), findsNothing);
      await open(tester, 'Datos del conductor');
      expect(
        find.text('Validación bloqueada · Escribe a soporte'),
        findsOneWidget,
      );
      await open(tester, 'Registro de conductor');
      expect(find.text('ruta ${RutasApp.soporteChat}'), findsOneWidget);
    });

    testWidgets('registro rechazado: el motivo', (tester) async {
      status.status = const DriverStatus(
        identity: IdentityState.verified,
        registration: DriverRegistration(
          rejection: IdentityRejection(byPhotos: false, reason: 'Placa'),
        ),
      );
      await pump(tester, isDriver: true);
      expect(find.text('Revisa tu registro de conductor'), findsOneWidget);
      expect(
        find.text('Un administrador encontró algo por corregir: Placa.'),
        findsOneWidget,
      );
      expect(find.text('Corregir registro'), findsOneWidget);
    });

    testWidgets('aprobado: sin aviso del registro', (tester) async {
      await pump(tester, isDriver: true);
      expect(find.text('Envía tu registro de conductor'), findsNothing);
      expect(find.text('Corregir registro'), findsNothing);
    });

    testWidgets('cliente sin vehículo: ni fila ni aviso', (tester) async {
      users.account = _clientWithPhoto;
      status.status = const DriverStatus(identity: IdentityState.verified);
      await pump(tester);
      expect(find.text('Registro de conductor'), findsNothing);
      expect(find.text('Envía tu registro de conductor'), findsNothing);
    });

    testWidgets('fila de la tarjeta: estados y subirla sola', (tester) async {
      for (final (value, label) in const [
        (
          DriverStatus(
            identity: IdentityState.verified,
            isActivated: true,
            cardInUse: true,
            cards: {
              'carro': VehicleCard(type: 'carro', state: CardState.approved),
            },
          ),
          'Aprobada',
        ),
        (
          DriverStatus(
            identity: IdentityState.verified,
            isActivated: true,
            cards: {
              'carro': VehicleCard(type: 'carro', state: CardState.inReview),
            },
          ),
          'En revisión',
        ),
        (
          DriverStatus(
            identity: IdentityState.verified,
            isActivated: true,
            cards: {
              'carro': VehicleCard(type: 'carro', state: CardState.rejected),
            },
          ),
          'Por corregir',
        ),
      ]) {
        status.status = value;
        await pump(tester, isDriver: true);
        await open(tester, 'Datos del conductor');
        expect(find.text('Tarjeta de propiedad'), findsOneWidget);
        expect(find.text(label), findsOneWidget, reason: label);
        await tester.pumpWidget(const SizedBox());
      }

      status.status = const DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
      );
      await pump(tester, isDriver: true);
      await open(tester, 'Datos del conductor');
      expect(find.text('Por enviar'), findsOneWidget);
      await open(tester, 'Tarjeta de propiedad');
      expect(find.text('ruta ${RutasApp.tarjetaPropiedad}'), findsOneWidget);

      // Sin foto ni modelo el servidor no la recibe: primero el vehículo.
      await tester.pumpWidget(const SizedBox());
      users.account = const AccountProfile(
        driver: DriverProfile(id: 'u1', plate: 'ABC123', vehicleType: 'carro'),
        vehicles: [Vehicle(type: 'carro', plate: 'ABC123')],
      );
      await pump(tester, isDriver: true);
      await open(tester, 'Datos del conductor');
      await open(tester, 'Tarjeta de propiedad');
      expect(find.byType(VehiclesScreen), findsOneWidget);
    });
  });

  testWidgets('foto sin aprobar marcada "Pendiente de aprobación" (RF-27)', (
    tester,
  ) async {
    users.account = _driver.copyWith(photoUrl: 'https://x/foto.jpg');
    status.status = const DriverStatus(identity: IdentityState.unverified);
    await pump(tester, isDriver: true);
    expect(find.text('Pendiente de aprobación'), findsOneWidget);

    status.emit(const DriverStatus(identity: IdentityState.verified));
    await tester.pumpAndSettle();
    expect(find.text('Pendiente de aprobación'), findsNothing);
  });

  testWidgets('sin conexión avisa, deja reintentar y llegar a Ajustes', (
    tester,
  ) async {
    final saved = users.account;
    users.account = null;
    await pump(tester);
    expect(find.text('No pudimos cargar tu perfil'), findsOneWidget);
    expect(find.text('Información del perfil'), findsNothing);
    expect(find.text('Ajustes'), findsOneWidget);

    users.account = saved;
    await open(tester, 'Reintentar');
    expect(find.text('Ana Pérez'), findsOneWidget);
  });

  testWidgets('cambiar de modo: si falla avisa y se puede reintentar', (
    tester,
  ) async {
    users
      ..account = _driver
      ..driverWriteResult = Result.error(Exception('unavailable'));
    await pump(tester, isDriver: true, size: const Size(390, 844));
    await open(tester, 'Volver a ser cliente');
    expect(find.text('No se pudo cambiar de modo'), findsOneWidget);
    expect(session.cached.role, isNull);

    users.driverWriteResult = const Result.ok(null);
    await open(tester, 'Volver a ser cliente');
    expect(session.cached.role, UserRole.client);
    expect(find.text('ruta ${RutasApp.clienteInicio}'), findsOneWidget);
  });

  testWidgets('editar: si falla sigue ahí; al guardar se ve el dato nuevo', (
    tester,
  ) async {
    users.updateProfileResult = Result.error(Exception('unavailable'));
    await pump(tester, size: const Size(390, 844));
    await open(tester, 'Información del perfil');
    await open(tester, 'Editar datos');
    await tester.enterText(find.byType(TextField).first, 'Laura');
    await open(tester, 'Guardar cambios');
    expect(find.text('No se pudo guardar'), findsOneWidget);
    expect(find.text('Editar perfil'), findsOneWidget);

    users
      ..updateProfileResult = const Result.ok(null)
      ..account = users.account!.copyWith(firstName: 'Laura');
    await open(tester, 'Guardar cambios');
    expect(find.text('Información del perfil'), findsOneWidget);
    expect(find.text('Laura Pérez'), findsOneWidget);
    expect(session.name, 'Laura');
  });

  testWidgets('cerrar sesión va al inicio de sesión', (tester) async {
    await pump(tester, size: const Size(390, 844));
    await open(tester, 'Ajustes');
    await open(tester, 'Cerrar sesión');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('ruta ${RutasApp.login}'), findsOneWidget);
    expect(session.loggedOut, isTrue);
  });
}
