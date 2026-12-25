import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/identity_validation/view_models/identity_validation_view_model.dart';
import 'package:taxi_app/ui/identity_validation/widgets/identity_validation_screen.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_identity_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';
import '../../../test_helpers/pump_screen.dart';

const _ownPhoto =
    'https://firebasestorage.googleapis.com/v0/b/x.appspot.com/o/'
    'usuarios%2Fu1%2Fperfil.jpg?alt=media';

AccountProfile _account(String photoUrl) => AccountProfile(
  driver: const DriverProfile(id: 'u1'),
  firstName: 'Ana',
  lastName: 'Pérez',
  phone: '3001234567',
  email: 'ana@example.com',
  photoUrl: photoUrl,
);

void main() {
  setUpAll(setupFirebaseForTests);

  late ScreenFakes fakes;
  late FakeDriverStatusRepository status;
  late FakeIdentityRepository identity;
  late List<FrontPhoto?> shots;
  late int cameraOpened;

  setUp(() {
    fakes = ScreenFakes();
    fakes.users.account = _account(_ownPhoto);
    status = FakeDriverStatusRepository();
    identity = FakeIdentityRepository();
    shots = [];
    cameraOpened = 0;
  });

  Future<void> pump(
    WidgetTester tester, {
    DriverStatus driver = DriverStatus.empty,
    CommissionProgram program = CommissionProgram.none,
    ({Size size, double scale, bool dark}) variant = (
      size: const Size(390, 844),
      scale: 1.0,
      dark: false,
    ),
  }) {
    status
      ..status = driver
      ..program = program;
    return fakes.pump(
      tester,
      IdentityValidationScreen(
        takePhoto: () async {
          cameraOpened++;
          return shots.removeAt(0);
        },
      ),
      variant: variant,
      providers: [
        Provider<DriverStatusRepository>.value(value: status),
        Provider<IdentityRepository>.value(value: identity),
      ],
    );
  }

  FrontPhoto face([int? faces = 1]) => (bytes: _png, faces: faces);

  /// Ningún botón ni ícono de galería o archivos (RF-11, CA-8).
  void expectNoGallery(WidgetTester tester) {
    final labels = tester
        .widgetList<AppButton>(find.byType(AppButton))
        .map((b) => b.label.toLowerCase());
    expect(labels.where((l) => l.contains('galer')), isEmpty);
    expect(labels.where((l) => l.contains('archivo')), isEmpty);
    expect(find.byIcon(Icons.photo_library_outlined), findsNothing);
    expect(find.byIcon(Icons.photo_library_rounded), findsNothing);
  }

  const consented = DriverStatus(consented: true);

  for (final v in screenVariants) {
    testWidgets('autorización: explica qué, para qué, quién y cuánto $v', (
      tester,
    ) async {
      await pump(tester, variant: v);
      expect(find.text('Validar identidad'), findsOneWidget);
      for (final text in [
        'Qué fotos',
        'Para qué',
        'Quién las ve',
        'Cuánto tiempo se guardan',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.textContaining('mayor de edad'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Autorizo y continuar'), findsOneWidget);
      expect(find.text('No autorizo'), findsOneWidget);
      // Sin autorizar no hay cámara (RF-9, CA-7).
      expect(find.textContaining('Tomar foto'), findsNothing);
      expectNoGallery(tester);
      expect(tester.takeException(), isNull);
    });

    for (final driver in [
      consented,
      const DriverStatus(consented: true, identity: IdentityState.inReview),
      const DriverStatus(
        consented: true,
        identity: IdentityState.rejected,
        attemptsUsed: 1,
        lastRejection: IdentityRejection(
          byPhotos: true,
          reason: 'La foto salió muy oscura y no se ve bien la cara.',
        ),
      ),
      const DriverStatus(
        consented: true,
        identity: IdentityState.blocked,
        attemptsUsed: 3,
      ),
      const DriverStatus(consented: true, identity: IdentityState.verified),
    ]) {
      testWidgets('${driver.identity} sin cortes $v', (tester) async {
        await pump(tester, driver: driver, variant: v);
        expect(tester.takeException(), isNull);
        expectNoGallery(tester);
      });
    }
  }

  testWidgets('no autorizar explica la consecuencia y lleva a soporte', (
    tester,
  ) async {
    await pump(tester, program: _active);
    await tapText(tester, 'No autorizo');
    expect(find.textContaining('no recibirás solicitudes'), findsOneWidget);
    await tapText(tester, 'Escribir a soporte');
    expect(
      find.text('ruta ${RutasApp.soporteChat} {userType: conductor}'),
      findsOneWidget,
    );
    expect(identity.calls, isEmpty);
    expect(cameraOpened, 0);
  });

  for (final role in [UserRole.driver, UserRole.client]) {
    testWidgets('$role: sin casilla; "Autorizo y continuar" activo al '
        'entrar (004 RF-12)', (tester) async {
      fakes.session.cached = CachedSession(role: role);
      await pump(tester);
      expect(find.textContaining('mayor de edad'), findsNothing);
      final button = find.widgetWithText(AppButton, 'Autorizo y continuar');
      expect(tester.widget<AppButton>(button).onPressed, isNotNull);
      await tapText(tester, 'Autorizo y continuar');
      expect(identity.calls, ['consent:2026-12-24']);
      expect(find.text('Tomar foto 1 de 3'), findsOneWidget);
    });
  }

  group('cliente (004 RF-25)', () {
    setUp(
      () => fakes.session.cached = const CachedSession(role: UserRole.client),
    );

    for (final v in screenVariants) {
      testWidgets('autorización con los textos del cliente $v', (tester) async {
        await pump(tester, variant: v);
        for (final text in [
          'Valida tu identidad',
          'Para cuidar a conductores y pasajeros, en Ride cada persona que '
              'pide un viaje confirma que es la de su foto de perfil.',
          'Te tomarás 3 fotos de tu cara con la cámara, en este momento. Un '
              'administrador de Ride las comparará a ojo con tu foto de '
              'perfil. No usamos reconocimiento facial automático.',
          'Solo los administradores de Ride. No las ven los conductores ni '
              'otros usuarios, y no las compartimos con nadie.',
          'Borramos estas fotos en cuanto el administrador decide. Guardamos '
              'tu foto de perfil aprobada mientras tengas tu cuenta.',
          'Puedes retirar tu autorización cuando quieras desde Cuenta. Si lo '
              'haces, borraremos las fotos y no podrás pedir viajes hasta '
              'validarte de nuevo.',
        ]) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        expect(find.textContaining('mayor de edad'), findsNothing);
        expect(find.textContaining(_forbidden), findsNothing);
        expect(find.textContaining('solicitudes'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('no autorizar: no puede pedir viajes y soporte como cliente', (
      tester,
    ) async {
      await pump(tester);
      await tapText(tester, 'No autorizo');
      expect(
        find.text('Sin autorización no podemos validarte'),
        findsOneWidget,
      );
      expect(
        find.text(
          'No tomaremos ni enviaremos ninguna foto. Sin validar tu identidad '
          'no puedes pedir viajes, pero puedes seguir usando el resto de '
          'Ride. Si tienes dudas, escríbenos por el chat de soporte.',
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Escribir a soporte');
      expect(
        find.text('ruta ${RutasApp.soporteChat} {userType: cliente}'),
        findsOneWidget,
      );
    });

    testWidgets('retirar, en revisión y validada', (tester) async {
      await pump(
        tester,
        driver: const DriverStatus(
          consented: true,
          identity: IdentityState.inReview,
        ),
      );
      expect(
        find.text(
          'Un administrador las comparará con tu foto de perfil y te '
          'avisaremos cuando termine. Mientras tanto puedes usar Ride, pero '
          'no pedir viajes.',
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Retirar mi autorización');
      expect(
        find.text(
          'Borraremos las fotos que enviaste para validar tu identidad. No '
          'podrás pedir viajes hasta que vuelvas a autorizar y un '
          'administrador te valide. Los intentos que ya usaste no se '
          'recuperan.',
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Cancelar');

      status.emit(
        const DriverStatus(consented: true, identity: IdentityState.verified),
      );
      await tester.pumpAndSettle();
      expect(find.text('Identidad validada'), findsOneWidget);
      expect(find.text('Ya puedes pedir viajes.'), findsOneWidget);
    });

    testWidgets('rechazada por los datos: sin vehículo ni placa', (
      tester,
    ) async {
      await pump(
        tester,
        driver: const DriverStatus(
          consented: true,
          identity: IdentityState.rejected,
          lastRejection: IdentityRejection(
            byPhotos: false,
            reason: 'El nombre no coincide.',
          ),
        ),
      );
      expect(
        find.textContaining('Corrige tus datos en Cuenta'),
        findsOneWidget,
      );
      expect(find.textContaining('placa'), findsNothing);
    });
  });

  testWidgets('autorizar lleva a las capturas', (tester) async {
    await pump(tester);
    await tapText(tester, 'Autorizo y continuar');
    expect(identity.calls, ['consent:$identityConsentVersion']);
    expect(find.text('Tomar foto 1 de 3'), findsOneWidget);
    expectNoGallery(tester);
  });

  testWidgets('con la foto de Google pide subir una propia antes, sin gastar '
      'intento (RF-10)', (tester) async {
    fakes.users.account = _account('https://lh3.googleusercontent.com/a/x');
    await pump(tester, driver: consented);
    expect(find.text('Subir foto de perfil'), findsOneWidget);
    expect(find.textContaining('no gasta ningún intento'), findsOneWidget);
    expect(find.textContaining('Tomar foto'), findsNothing);
  });

  testWidgets('con dos caras pide repetirla; con tres fotos envía y queda en '
      'revisión (RF-12, RF-13)', (tester) async {
    shots = [face(2), face(), face(), face()];
    await pump(tester, driver: consented);
    await tapText(tester, 'Tomar foto 1 de 3');
    expect(find.textContaining('más de una cara'), findsOneWidget);
    expect(find.text('Tomar foto 1 de 3'), findsOneWidget);

    await tapText(tester, 'Tomar foto 1 de 3');
    await tapText(tester, 'Tomar foto 2 de 3');
    await tapText(tester, 'Tomar foto 3 de 3');
    expect(find.textContaining('más de una cara'), findsNothing);
    await tapText(tester, 'Enviar fotos');
    expect(identity.submitted.single, hasLength(3));
    expect(find.text('Tus fotos están en revisión'), findsOneWidget);
    expect(find.textContaining('Tomar foto'), findsNothing);
  });

  testWidgets('sin red al enviar lo dice y deja reintentar (RF-14)', (
    tester,
  ) async {
    shots = [face(), face(), face()];
    await pump(tester, driver: consented);
    for (var i = 1; i <= 3; i++) {
      await tapText(tester, 'Tomar foto $i de 3');
    }
    identity.error = const NoConnectionException();
    await tapText(tester, 'Enviar fotos');
    expect(find.textContaining('No tienes conexión'), findsOneWidget);
    identity.error = null;
    await tapText(tester, 'Enviar fotos');
    expect(identity.submitted, hasLength(1));
  });

  testWidgets('rechazada: motivo, intentos y cómo corregir (RF-19)', (
    tester,
  ) async {
    await pump(
      tester,
      driver: const DriverStatus(
        consented: true,
        identity: IdentityState.rejected,
        attemptsUsed: 2,
        lastRejection: IdentityRejection(byPhotos: true, reason: 'Foto oscura'),
      ),
    );
    expect(find.text('Foto oscura'), findsOneWidget);
    expect(find.text('Te queda 1 intento'), findsOneWidget);
    expect(find.text('Tomar foto 1 de 3'), findsOneWidget);
  });

  testWidgets('rechazada por los datos: no gastó intento', (tester) async {
    await pump(
      tester,
      driver: const DriverStatus(
        consented: true,
        identity: IdentityState.rejected,
        lastRejection: IdentityRejection(
          byPhotos: false,
          reason: 'La placa no coincide',
        ),
      ),
    );
    expect(find.text('La placa no coincide'), findsOneWidget);
    expect(find.textContaining('no gastó un intento'), findsOneWidget);
    expect(find.text('Te quedan 3 intentos'), findsOneWidget);
  });

  testWidgets('bloqueada: soporte y nada para enviar (RF-21)', (tester) async {
    await pump(
      tester,
      driver: const DriverStatus(
        consented: true,
        identity: IdentityState.blocked,
        attemptsUsed: 3,
      ),
    );
    expect(find.textContaining('Tomar foto'), findsNothing);
    expect(find.text('Enviar fotos'), findsNothing);
    await tapText(tester, 'Escribir a soporte');
    expect(
      find.text('ruta ${RutasApp.soporteChat} {userType: conductor}'),
      findsOneWidget,
    );
  });

  group('textos por fase (002 RF-47, CA-28)', () {
    void expectNothingForbidden() {
      expect(find.textContaining(_forbidden), findsNothing);
    }

    testWidgets('autorización: en la fase previa, obligatoria para aceptar', (
      tester,
    ) async {
      await pump(tester);
      expect(
        find.text(
          'La validación es obligatoria para aceptar solicitudes, y pronto lo '
          'será también para recibirlas. Si te validas ahora, no tendrás que '
          'hacer nada más cuando lo sea.',
        ),
        findsOneWidget,
      );
      expectNothingForbidden();
      await tapText(tester, 'No autorizo');
      expect(
        find.text('Sin autorización no podemos validarte'),
        findsOneWidget,
      );
      expect(
        find.text(
          'No tomaremos ni enviaremos ninguna foto. Sin validar tu identidad '
          'no puedes aceptar solicitudes, aunque te sigan llegando. Si tienes '
          'dudas, escríbenos por el chat de soporte.',
        ),
        findsOneWidget,
      );
      expectNothingForbidden();
    });

    testWidgets('autorización: desde la entrada en vigor, la de hoy', (
      tester,
    ) async {
      await pump(tester, program: _active);
      expect(
        find.textContaining(
          'Mientras tu identidad no esté validada no recibes',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('pronto lo será'), findsNothing);
    });

    testWidgets('grupo de prueba desde su fecha: la de hoy', (tester) async {
      await pump(
        tester,
        driver: DriverStatus(testerSince: DateTime(2026, 12, 1)),
      );
      expect(
        find.textContaining(
          'Mientras tu identidad no esté validada no recibes',
        ),
        findsOneWidget,
      );
    });

    testWidgets('retirar: en la fase previa, no podrá aceptar', (tester) async {
      await pump(tester, driver: consented);
      await tapText(tester, 'Retirar mi autorización');
      expect(
        find.text(
          'Borraremos las fotos que enviaste para validar tu identidad. No '
          'podrás aceptar solicitudes hasta que vuelvas a autorizar y un '
          'administrador te valide. Los intentos que ya usaste no se '
          'recuperan.',
        ),
        findsOneWidget,
      );
      expectNothingForbidden();
    });

    testWidgets('retirar: desde la entrada en vigor, el de hoy', (
      tester,
    ) async {
      await pump(tester, driver: consented, program: _active);
      await tapText(tester, 'Retirar mi autorización');
      expect(find.textContaining('No recibirás solicitudes'), findsOneWidget);
    });

    testWidgets('en revisión y validada, por fase', (tester) async {
      const inReview = DriverStatus(
        consented: true,
        identity: IdentityState.inReview,
      );
      const verified = DriverStatus(
        consented: true,
        identity: IdentityState.verified,
        isActivated: true,
      );
      await pump(tester, driver: inReview);
      expect(
        find.text(
          'Un administrador las comparará con tu foto de perfil y te '
          'avisaremos cuando termine. Mientras tanto te siguen llegando '
          'solicitudes, pero no puedes aceptarlas.',
        ),
        findsOneWidget,
      );
      expectNothingForbidden();
      await pump(tester, driver: verified);
      expect(find.text('Identidad validada'), findsOneWidget);
      expect(find.text('Ya puedes aceptar solicitudes.'), findsOneWidget);

      await pump(tester, driver: inReview, program: _active);
      expect(
        find.textContaining('Mientras tanto no recibes solicitudes.'),
        findsOneWidget,
      );
      await pump(tester, driver: verified, program: _active);
      expect(find.text('Ya puedes recibir solicitudes.'), findsOneWidget);
    });

    testWidgets('validado sin el registro aprobado: no dice que ya puede', (
      tester,
    ) async {
      await pump(
        tester,
        driver: const DriverStatus(
          consented: true,
          identity: IdentityState.verified,
        ),
      );
      expect(
        find.text('Para conducir, falta aprobar tu registro de conductor.'),
        findsOneWidget,
      );
      expect(find.text('Ya puedes aceptar solicitudes.'), findsNothing);
    });

    testWidgets('al activar la comisión cambia sin reiniciar', (tester) async {
      await pump(
        tester,
        driver: const DriverStatus(
          consented: true,
          identity: IdentityState.verified,
          isActivated: true,
        ),
      );
      expect(find.text('Ya puedes aceptar solicitudes.'), findsOneWidget);
      status.emitProgram(_active);
      await tester.pumpAndSettle();
      expect(find.text('Ya puedes recibir solicitudes.'), findsOneWidget);
    });
  });

  testWidgets('retirar la autorización pide confirmar (RF-37)', (tester) async {
    await pump(tester, driver: consented);
    await tapText(tester, 'Retirar mi autorización');
    expect(find.text('¿Retirar tu autorización?'), findsOneWidget);
    await tapText(tester, 'Cancelar');
    expect(identity.calls, isEmpty);

    await tapText(tester, 'Retirar mi autorización');
    await tapText(tester, 'Retirar');
    expect(identity.calls, ['withdraw']);
    expect(find.text('Autorizo y continuar'), findsOneWidget);
  });
}

final _active = CommissionProgram(startsAt: DateTime(2026, 12, 1));

/// En la fase previa nada dice que no recibe por la identidad ni habla de
/// membresía, comisión, saldo o pagos (002 RF-47).
final _forbidden = RegExp(
  r'no recib|membres[ií]a|comisi[oó]n|saldo|pago|cr[eé]dito|moneda|puntos|'
  r'premium|desbloque',
  caseSensitive: false,
);

/// PNG de 1×1: `Image.memory` necesita una imagen válida.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);
