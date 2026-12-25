import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/routing/app_routes.dart';
import 'package:taxi_app/ui/admin_identity/widgets/admin_identity_list_view.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart';
import 'package:taxi_app/ui/admin_identity/widgets/admin_identity_review_screen.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../testing/fakes/fake_identity_repository.dart';
import '../../../testing/fakes/fake_managed_user_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';
import 'admin_identity_view_model_test.dart'
    show FailingIdentityRepository, fakeReview, inReview;
import 'admin_vehicle_review_test.dart' show card, loose;

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeIdentityRepository identity;
  late FakeDriverStatusRepository statuses;
  final now = DateTime.now();

  setUp(() {
    identity = FakeIdentityRepository()
      ..pending = [
        fakeReview(
          at: now.subtract(const Duration(hours: 2)),
          previous: 'https://foto/vieja',
          attemptsUsed: 1,
        ),
        fakeReview(driverId: 'd2', at: now),
      ]
      ..decisions['d1'] = [
        IdentityDecision(
          type: IdentityDecisionType.rejectedPhotos,
          reason: 'La cara no se ve',
          at: now,
        ),
      ];
    statuses = FakeDriverStatusRepository(
      status: inReview(previous: 'https://foto/vieja', attemptsUsed: 1),
    );
  });

  /// Con su registro "Ser conductor" y la tarjeta en revisión.
  DriverStatus withRegistration() => inReview(
    previous: 'https://foto/vieja',
    attemptsUsed: 1,
    registration: const DriverRegistration(pending: true, cardType: 'carro'),
    cards: {'carro': card(withRegistration: true)},
  );

  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    ({Size size, double scale, bool dark})? variant,
    bool settle = true,
  }) => ScreenFakes().pump(
    tester,
    screen,
    settle: settle,
    providers: [
      Provider<IdentityRepository>.value(value: identity),
      Provider<DriverStatusRepository>.value(value: statuses),
      Provider<ManagedUserRepository>.value(
        value: FakeManagedUserRepository([
          fakeManagedDriver(requested: true),
          fakeManagedDriver(id: 'd2', firstName: 'Luz'),
          fakeManagedClient(),
        ]),
      ),
    ],
    variant: variant ?? screenVariants[1],
  );

  Finder button(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );

  bool enabled(WidgetTester tester, String label) =>
      tester.widget<ButtonStyleButton>(button(label).last).onPressed != null;

  for (final v in screenVariants) {
    final name =
        '${v.size.width.toInt()} ×${v.scale}${v.dark ? ' en oscuro' : ''}';

    testWidgets('la lista y la revisión se acomodan a $name', (tester) async {
      statuses.status = withRegistration();
      await show(tester, const AdminIdentityListView(), variant: v);
      expect(find.text('Conductores 2'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Luz Ortiz'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      // En el orden del servidor: la más antigua primero.
      expect(
        tester.getTopLeft(find.text('Jairo Ortiz')).dy,
        lessThan(tester.getTopLeft(find.text('Luz Ortiz')).dy),
      );
      expect(tester.takeException(), isNull);

      await tapText(tester, 'Jairo Ortiz');
      expect(find.text('Revisar identidad'), findsOneWidget);
      expect(find.text('Foto propuesta'), findsOneWidget);
      expect(find.text('Aprobada antes'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('La cara no se ve'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // El vehículo y la tarjeta se deciden después.
      expect(find.text('Frente'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('el aviso "Nuevo conductor por validar" abre la lista', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    final route =
        AppRoutes.onGenerateRoute(
              const RouteSettings(name: RutasApp.adminIdentidad),
            )
            as MaterialPageRoute;
    expect(
      route.builder(tester.element(find.byType(SizedBox))),
      isA<AdminIdentityListView>(),
    );
  });

  testWidgets('pestañas y pasos; la tarjeta abre su revisión (RF-17)', (
    tester,
  ) async {
    identity.pending = [
      fakeReview(),
      IdentityReview.of('c1', inReview(role: AccountRole.client))!,
      ...IdentityReview.cardsOf('d2', loose()),
    ];
    statuses.status = loose();
    await show(tester, const AdminIdentityListView());
    expect(find.text('1 de 3 · Identidad'), findsOneWidget);
    expect(find.text('3 de 3 · Tarjeta'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsNothing);
    await tapText(tester, 'Clientes 1');
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('Intento 1 de 3'), findsOneWidget);
    expect(find.text('Jairo Ortiz'), findsNothing);

    await tapText(tester, 'Conductores 2');
    await tapText(tester, 'Tarjeta');
    expect(find.text('Jairo Ortiz'), findsNothing);
    await tapText(tester, 'Luz Ortiz');
    expect(find.text('Revisar tarjeta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cliente: su rol, sin vehículo ni placa (RF-14, RF-15)', (
    tester,
  ) async {
    statuses.status = inReview(role: AccountRole.client);
    await show(tester, const AdminIdentityReviewScreen(driverId: 'c1'));
    expect(find.text('Cliente'), findsOneWidget);
    expect(find.text('Placa'), findsNothing);
    expect(find.text('Tarjeta de propiedad'), findsNothing);
    expect(find.text('Los datos'), findsOneWidget);
  });

  testWidgets('identidad primero y luego el registro (respuesta 34)', (
    tester,
  ) async {
    statuses.status = inReview(
      registration: const DriverRegistration(cardType: 'carro'),
      cards: {'carro': card(withRegistration: true)},
    );
    identity.approval = const IdentityApproval(
      identity: IdentityState.verified,
      role: AccountRole.driver,
      activated: false,
      registrationPending: true,
    );
    await show(tester, const AdminIdentityReviewScreen(driverId: 'd1'));
    expect(find.textContaining('También envió su registro'), findsOneWidget);
    expect(find.text('Los datos'), findsNothing);
    await tester.tap(button('Aprobar identidad').last);
    await tester.pump();
    await tester.pump();
    statuses.emit(
      statuses.status = DriverStatus(
        identity: IdentityState.verified,
        registration: const DriverRegistration(
          pending: true,
          cardType: 'carro',
        ),
        cards: {'carro': card(withRegistration: true)},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Revisar registro'), findsOneWidget);
    expect(find.text('Identidad validada'), findsOneWidget);
    expect(find.text('Frente'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(button('Aprobar').last);
    await tester.pumpAndSettle();
    expect(identity.calls.last, 'approveRegistration:d1:tarjeta:t1');
    expect(find.text('anterior'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('de 10 en 10, y al aprobar sale de la lista', (tester) async {
    identity.pending = [
      for (var i = 1; i <= 11; i++)
        IdentityReview.of('c$i', inReview(role: AccountRole.client))!,
    ];
    await show(tester, const AdminIdentityListView(showClients: true));
    expect(find.byType(ManagedUserTile), findsNWidgets(10));
    await tester.ensureVisible(find.text('1 a 10 de 11'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('10 siguientes'));
    await tester.pumpAndSettle();
    expect(find.byType(ManagedUserTile), findsOneWidget);
    expect(find.text('11 a 11 de 11'), findsOneWidget);
    // Aprobado el de la segunda página: queda la primera, sin flechas.
    identity.emitPending(identity.pending.take(10).toList());
    await tester.pumpAndSettle();
    expect(find.byType(ManagedUserTile), findsNWidgets(10));
    expect(find.byTooltip('10 siguientes'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin pendientes lo dice', (tester) async {
    identity.pending = [];
    await show(tester, const AdminIdentityListView());
    expect(find.text('Nada por validar'), findsOneWidget);
  });

  testWidgets('si no se pudo cargar deja reintentar', (tester) async {
    identity = FailingIdentityRepository();
    await show(tester, const AdminIdentityListView());
    expect(find.text('No se pudieron cargar las revisiones'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('muestra la copia del servidor, decodificada al tamaño del '
      'recuadro', (tester) async {
    statuses.status = inReview(
      previous: 'https://foto/vieja',
      reference: 'c/referencia.jpg',
    );
    await show(tester, const AdminIdentityReviewScreen(driverId: 'd1'));
    final images = tester
        .widgetList<Image>(find.byType(Image))
        .map((i) => i.image)
        .whereType<ResizeImage>()
        .toList();
    String urlOf(ResizeImage i) => (i.imageProvider as NetworkImage).url;
    expect(images.map(urlOf), [
      'https://files/c/referencia.jpg',
      'https://foto/vieja',
      'https://files/c/1.jpg',
      'https://files/c/2.jpg',
      'https://files/c/3.jpg',
    ]);
    // Nunca la foto completa de 1280 px en un recuadro pequeño.
    expect(images.every((i) => i.width! < 1280), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('las fotos aparecen aunque lleguen después de lo demás', (
    tester,
  ) async {
    identity.photosGate = Completer<void>();
    await show(
      tester,
      const AdminIdentityReviewScreen(driverId: 'd1'),
      settle: false,
    );
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    identity.photosGate!.complete();
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .map(
            (i) => ((i.image as ResizeImage).imageProvider as NetworkImage).url,
          ),
      contains('https://files/c/1.jpg'),
    );
  });

  testWidgets('si no llegan las fotos deja reintentar', (tester) async {
    identity.photosGate = Completer<void>();
    await show(
      tester,
      const AdminIdentityReviewScreen(driverId: 'd1'),
      settle: false,
    );
    identity.error = const AppException('No se pudieron cargar las fotos.');
    identity.photosGate!.complete();
    await tester.pump();
    await tester.pump();
    expect(
      find.widgetWithText(LoadError, 'No se pudieron cargar las fotos'),
      findsOneWidget,
    );
    expect(find.widgetWithText(LoadError, 'Reintentar'), findsOneWidget);
  });

  testWidgets('una foto que no descarga deja reintentar, sin quedarse '
      'cargando', (tester) async {
    // En los tests toda descarga responde 400.
    await show(tester, const AdminIdentityReviewScreen(driverId: 'd1'));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Reintentar'), findsNWidgets(5));

    await tester.tap(find.text('Reintentar').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(1)), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Reintentar'), findsNWidgets(5));
  });

  testWidgets('sin motivo no se puede rechazar', (tester) async {
    await show(tester, const AdminIdentityReviewScreen(driverId: 'd1'));
    expect(enabled(tester, 'Rechazar'), isFalse);
    expect(enabled(tester, 'Aprobar identidad'), isTrue);

    // Con registro solo se rechaza aquí por las fotos.
    await tapText(tester, 'Las fotos');
    expect(enabled(tester, 'Rechazar'), isFalse);
    await tester.enterText(find.byType(TextField), 'No se ve la cara');
    await tester.pumpAndSettle();
    // Con el teclado abierto los botones de abajo se ocultan.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(find.textContaining('Aprobar'), findsNothing);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(enabled(tester, 'Rechazar'), isTrue);

    await tester.tap(button('Rechazar').last);
    await tester.pumpAndSettle();
    expect(identity.calls.last, 'reject:d1:e1:fotos');
    expect(find.text('anterior'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('si otro administrador ya la resolvió, vuelve con el aviso', (
    tester,
  ) async {
    await show(tester, const AdminIdentityReviewScreen(driverId: 'd1'));
    identity.error = const AppException(
      'Otro administrador ya resolvió esta revisión.',
    );
    await tester.tap(button('Aprobar identidad').last);
    await tester.pumpAndSettle();
    expect(find.text('anterior'), findsOneWidget);
    expect(
      find.text('Otro administrador ya resolvió esta revisión.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('validado: el texto según la fase de ese conductor (002 '
      'RF-47)', (tester) async {
    statuses.status = const DriverStatus(identity: IdentityState.verified);
    await show(tester, const AdminIdentityReviewScreen(driverId: 'd1'));
    expect(find.text('Identidad validada'), findsOneWidget);
    expect(find.text('Ya puede aceptar solicitudes.'), findsOneWidget);

    statuses.emitProgram(CommissionProgram(startsAt: DateTime(2026, 12, 1)));
    await tester.pumpAndSettle();
    expect(find.text('Ya puede recibir solicitudes.'), findsOneWidget);
  });

  testWidgets('validado del grupo de prueba desde su fecha: el de hoy', (
    tester,
  ) async {
    statuses.status = DriverStatus(
      identity: IdentityState.verified,
      testerSince: DateTime(2026, 12, 1),
    );
    await show(tester, const AdminIdentityReviewScreen(driverId: 'd1'));
    expect(find.text('Ya puede recibir solicitudes.'), findsOneWidget);
  });

  testWidgets('bloqueado: desbloquear', (tester) async {
    statuses.status = const DriverStatus(
      identity: IdentityState.blocked,
      attemptsUsed: 3,
    );
    await show(tester, const AdminIdentityReviewScreen(driverId: 'd1'));
    expect(find.text('Bloqueado'), findsOneWidget);
    expect(find.text('Aprobar'), findsNothing);
    await tester.tap(button('Desbloquear').last);
    await tester.pumpAndSettle();
    expect(identity.calls, ['unlock:d1']);
    expect(find.text('anterior'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
