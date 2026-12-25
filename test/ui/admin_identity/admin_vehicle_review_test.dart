import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/admin_identity/view_models/admin_identity_view_model.dart';
import 'package:taxi_app/ui/admin_identity/widgets/admin_vehicle_review_screen.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../testing/fakes/fake_identity_repository.dart';
import '../../../testing/fakes/fake_managed_user_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';

final _at = DateTime(2026, 12, 22, 9);

VehicleCard card({
  String type = 'carro',
  String id = 't1',
  bool withRegistration = false,
  String plate = 'ABC123',
}) => VehicleCard(
  type: type,
  plate: plate,
  state: CardState.inReview,
  submissionId: id,
  submittedAt: _at,
  frontPath: 'tarjetas/d1/$id/frente.jpg',
  backPath: 'tarjetas/d1/$id/reverso.jpg',
  withRegistration: withRegistration,
);

/// Validado con su registro "Ser conductor" en revisión; con tarjeta si
/// [withCard].
DriverStatus registration({bool withCard = true, String cardId = 't1'}) =>
    DriverStatus(
      identity: IdentityState.verified,
      registration: DriverRegistration(
        submittedAt: _at,
        pending: true,
        cardType: withCard ? 'carro' : null,
      ),
      cards: {if (withCard) 'carro': card(id: cardId, withRegistration: true)},
    );

/// Conductor aprobado con la tarjeta de la moto suelta en revisión.
DriverStatus loose({String id = 't2'}) => DriverStatus(
  identity: IdentityState.verified,
  isActivated: true,
  cards: {'moto': card(type: 'moto', id: id, plate: 'XYZ12D')},
);

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeIdentityRepository identity;
  late FakeDriverStatusRepository statuses;

  setUp(() {
    identity = FakeIdentityRepository();
    statuses = FakeDriverStatusRepository(status: registration());
  });

  test('el conductor cambia la foto mientras se revisa: se cierra; lo que se '
      'decide lleva lo que se vio', () async {
    ManagedUser withPhoto(String photo) => ManagedUser(
      isDriver: true,
      profile: AccountProfile(
        driver: const DriverProfile(id: 'd1', vehicleType: 'carro'),
        vehicles: [Vehicle(type: 'carro', photoUrl: photo, model: 'Spark')],
      ),
    );
    final users = FakeManagedUserRepository([withPhoto('a')]);
    AdminVehicleReviewViewModel open() => AdminVehicleReviewViewModel(
      driverId: 'd1',
      identity: identity,
      users: users,
      statuses: statuses,
    );
    var vm = open();
    await pumpEventQueue();
    expect(vm.outcome, isNull);
    users.emit([withPhoto('b')]);
    await pumpEventQueue();
    expect(vm.outcome!.title, 'El vehículo cambió');
    vm.dispose();

    vm = open();
    await pumpEventQueue();
    await vm.approve.execute();
    expect(identity.vehicleSeen!.photoUrl, 'b');
    vm.dispose();
  });

  AdminVehicleReviewViewModel build({String? cardType}) =>
      AdminVehicleReviewViewModel(
        driverId: 'd1',
        cardType: cardType,
        identity: identity,
        users: FakeManagedUserRepository([fakeManagedDriver()]),
        statuses: statuses,
      );

  group('registro sin fotos (RF-33)', () {
    test(
      'muestra la tarjeta del registro y al aprobar manda su envío',
      () async {
        final vm = build();
        await pumpEventQueue();
        expect(vm.isLoading, isFalse);
        expect(vm.isRegistration, isTrue);
        expect(vm.card!.submissionId, 't1');
        expect(vm.cardUrls!.front, 'https://files/tarjetas/d1/t1/frente.jpg');
        await vm.approve.execute();
        expect(identity.calls.last, 'approveRegistration:d1:tarjeta:t1');
        expect(vm.outcome!.ok, isTrue);
        expect(vm.outcome!.title, 'Registro aprobado');
        vm.dispose();
      },
    );

    test('sin tarjeta: lo dice y aprueba sin tarjetaVista', () async {
      statuses.status = registration(withCard: false);
      final vm = build();
      await pumpEventQueue();
      expect(vm.card, isNull);
      await vm.approve.execute();
      expect(identity.calls.last, 'approveRegistration:d1');
      expect(
        vm.outcome!.message,
        contains('Sin tarjeta de propiedad: la enviará después.'),
      );
      vm.dispose();
    });

    test('si no se vieron las fotos de la tarjeta, no la aprueba', () async {
      identity.error = const AppException('sin red');
      final vm = build();
      await pumpEventQueue();
      expect(vm.cardPhotos.error, isTrue);
      identity.error = null;
      await vm.approve.execute();
      expect(identity.calls.last, 'approveRegistration:d1');
      vm.dispose();
    });

    test('rechazar sin motivo no envía; con motivo, sí', () async {
      final vm = build();
      await pumpEventQueue();
      await vm.reject.execute('   ');
      expect(identity.calls.where((c) => c.startsWith('reject')), isEmpty);
      expect(vm.outcome, isNull);
      // Tampoco sin decir qué falla.
      await vm.reject.execute('La placa no coincide');
      expect(identity.calls.where((c) => c.startsWith('reject')), isEmpty);
      vm.rejectedPart = RejectedPart.card;
      await vm.reject.execute(' La placa no coincide ');
      expect(
        identity.calls.last,
        'rejectRegistration:d1:tarjeta:La placa no coincide',
      );
      expect(vm.outcome!.ok, isTrue);
      vm.dispose();
    });

    test('si otro administrador lo decidió mientras se mira, ya no está '
        'pendiente', () async {
      final vm = build();
      await pumpEventQueue();
      statuses.emit(
        const DriverStatus(identity: IdentityState.verified, isActivated: true),
      );
      await pumpEventQueue();
      expect(vm.outcome!.ok, isFalse);
      expect(vm.outcome!.title, 'Ya no está pendiente');
      vm.dispose();
    });

    test('si reenvía con otra tarjeta mientras se mira, ya no está '
        'pendiente', () async {
      final vm = build();
      await pumpEventQueue();
      statuses.emit(registration(cardId: 't9'));
      await pumpEventQueue();
      expect(vm.outcome!.title, 'Ya no está pendiente');
      vm.dispose();
    });
  });

  group('tarjeta suelta (RF-40, RF-41)', () {
    setUp(() => statuses.status = loose());

    test('aprobar decide esa tarjeta', () async {
      final vm = build(cardType: 'moto');
      await pumpEventQueue();
      expect(vm.isRegistration, isFalse);
      expect(vm.card!.plate, 'XYZ12D');
      await vm.approve.execute();
      expect(identity.calls.last, 'approveCard:d1:moto:t2');
      expect(vm.outcome!.title, 'Tarjeta aprobada');
      vm.dispose();
    });

    test('sin las fotos de la tarjeta no la aprueba (D-19)', () async {
      identity.error = const AppException('sin red');
      final vm = build(cardType: 'moto');
      await pumpEventQueue();
      expect(vm.cardPhotos.error, isTrue);
      expect(vm.canApprove, isFalse);
      identity.error = null;
      await vm.approve.execute();
      expect(vm.approve.error, isTrue);
      expect(identity.calls.where((c) => c.startsWith('approve')), isEmpty);
      expect(vm.outcome, isNull);
      // Rechazar sí se puede.
      vm.rejectedPart = RejectedPart.card;
      await vm.reject.execute('Borrosa');
      expect(identity.calls.last, 'rejectCard:d1:moto:t2:tarjeta:Borrosa');
      vm.dispose();
    });

    test('rechazar exige el motivo', () async {
      final vm = build(cardType: 'moto');
      await pumpEventQueue();
      await vm.reject.execute('');
      expect(identity.calls.where((c) => c.startsWith('reject')), isEmpty);
      // Y qué falla: la tarjeta o el vehículo.
      await vm.reject.execute('No es esa moto');
      expect(identity.calls.where((c) => c.startsWith('reject')), isEmpty);
      vm.rejectedPart = RejectedPart.vehicle;
      await vm.reject.execute('No es esa moto');
      expect(
        identity.calls.last,
        'rejectCard:d1:moto:t2:vehiculo:No es esa moto',
      );
      vm.dispose();
    });

    test('ya resuelta al abrirla: lo dice y cierra', () async {
      statuses.status = const DriverStatus(identity: IdentityState.verified);
      final vm = build(cardType: 'moto');
      await pumpEventQueue();
      expect(vm.outcome!.title, 'Ya no está pendiente');
      vm.dispose();
    });

    test('sin conexión no cierra: deja reintentar', () async {
      final vm = build(cardType: 'moto');
      await pumpEventQueue();
      identity.error = const NoConnectionException();
      await vm.approve.execute();
      expect(vm.outcome, isNull);
      expect(vm.approve.error, isTrue);
      vm.dispose();
    });

    test('otro error (ya decidida) cierra con el mensaje', () async {
      final vm = build(cardType: 'moto');
      await pumpEventQueue();
      identity.error = const AppException('Otro administrador ya la decidió.');
      await vm.approve.execute();
      expect(vm.outcome!.ok, isFalse);
      expect(vm.outcome!.message, 'Otro administrador ya la decidió.');
      vm.dispose();
    });
  });

  group('pantalla', () {
    Future<void> show(
      WidgetTester tester, {
      String? cardType,
      ({Size size, double scale, bool dark})? variant,
    }) => ScreenFakes().pump(
      tester,
      AdminVehicleReviewScreen(driverId: 'd1', cardType: cardType),
      providers: [
        Provider<IdentityRepository>.value(value: identity),
        Provider<DriverStatusRepository>.value(value: statuses),
        Provider<ManagedUserRepository>.value(
          value: FakeManagedUserRepository([fakeManagedDriver()]),
        ),
      ],
      variant: variant ?? screenVariants[1],
    );

    Finder button(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );

    for (final v in screenVariants) {
      final name =
          '${v.size.width.toInt()} ×${v.scale}${v.dark ? ' en oscuro' : ''}';
      testWidgets('registro con tarjeta se acomoda a $name', (tester) async {
        await show(tester, variant: v);
        expect(find.text('Revisar registro'), findsOneWidget);
        expect(find.text('Registro de conductor'), findsOneWidget);
        expect(find.text('Frente'), findsOneWidget);
        expect(find.text('Reverso'), findsOneWidget);
        expect(find.text('Aprobar'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('tarjeta suelta se acomoda a $name', (tester) async {
        statuses.status = loose();
        await show(tester, cardType: 'moto', variant: v);
        expect(find.text('Revisar tarjeta'), findsOneWidget);
        expect(find.text('Tarjeta de propiedad'), findsWidgets);
        await tester.scrollUntilVisible(
          find.text('XYZ12D'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('registro que reutiliza una tarjeta aprobada: la muestra', (
      tester,
    ) async {
      statuses.status = const DriverStatus(
        identity: IdentityState.verified,
        registration: DriverRegistration(pending: true, cardType: 'carro'),
        cards: {
          'carro': VehicleCard(
            type: 'carro',
            plate: 'ABC123',
            state: CardState.approved,
            submissionId: 't1',
            frontPath: 'tarjetas/d1/t1/frente.jpg',
            backPath: 'tarjetas/d1/t1/reverso.jpg',
          ),
        },
      );
      await show(tester);
      expect(find.textContaining('Ya aprobada'), findsOneWidget);
      expect(find.text('Frente'), findsOneWidget);
      expect(find.textContaining('la enviará después'), findsNothing);
    });

    testWidgets('registro sin tarjeta lo dice', (tester) async {
      statuses.status = registration(withCard: false);
      await show(tester);
      expect(
        find.text('Sin tarjeta de propiedad: la enviará después.'),
        findsOneWidget,
      );
      expect(find.text('Frente'), findsNothing);
    });

    testWidgets('rechazar pide el motivo; sin él no envía', (tester) async {
      statuses.status = loose();
      await show(tester, cardType: 'moto');
      await tester.tap(button('Rechazar').last);
      await tester.pumpAndSettle();
      expect(find.text('Motivo'), findsOneWidget);
      // Sin motivo no envía.
      await tester.tap(button('Rechazar').last);
      await tester.pumpAndSettle();
      expect(identity.calls.where((c) => c.startsWith('reject')), isEmpty);
      expect(find.text('Escribe el motivo.'), findsOneWidget);
      // Cancelar no envía.
      await tester.tap(button('Cancelar'));
      await tester.pumpAndSettle();
      expect(identity.calls.where((c) => c.startsWith('reject')), isEmpty);

      await tester.tap(button('Rechazar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('La tarjeta o la placa'));
      await tester.enterText(find.byType(TextField), 'No se lee la placa');
      await tester.tap(button('Rechazar').last);
      await tester.pumpAndSettle();
      expect(
        identity.calls.last,
        'rejectCard:d1:moto:t2:tarjeta:No se lee la placa',
      );
      expect(find.text('anterior'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('rechazar el registro pide qué falla', (tester) async {
      await show(tester, variant: screenVariants.first);
      await tester.tap(button('Rechazar').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Es otro modelo');
      await tester.tap(button('Rechazar').last);
      await tester.pumpAndSettle();
      expect(identity.calls.where((c) => c.startsWith('reject')), isEmpty);
      await tester.ensureVisible(find.text('El vehículo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('El vehículo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Se borran la foto, el modelo'), findsOne);
      await tester.tap(button('Rechazar').last);
      await tester.pumpAndSettle();
      expect(
        identity.calls.last,
        'rejectRegistration:d1:vehiculo:Es otro modelo',
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('tarjeta suelta: "Aprobar" bloqueado sin sus fotos', (
      tester,
    ) async {
      statuses.status = loose();
      identity.error = const AppException('sin red');
      await show(tester, cardType: 'moto');
      expect(
        tester.widget<ButtonStyleButton>(button('Aprobar').last).onPressed,
        isNull,
      );
      expect(
        tester.widget<ButtonStyleButton>(button('Rechazar').last).onPressed,
        isNotNull,
      );
    });

    testWidgets('aprobar manda la tarjeta vista y vuelve con el aviso', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(button('Aprobar').last);
      await tester.pumpAndSettle();
      expect(identity.calls.last, 'approveRegistration:d1:tarjeta:t1');
      expect(find.text('Registro aprobado'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}
