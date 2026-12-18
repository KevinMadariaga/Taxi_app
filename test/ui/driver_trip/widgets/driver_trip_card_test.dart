import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taxi_app/ui/driver_trip/view_models/driver_trip_view_model.dart';
import 'package:taxi_app/ui/driver_trip/widgets/driver_trip_card.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';

import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';

import '../../../../testing/fakes/fake_driver_pause_repository.dart';
import '../../../../testing/fakes/fake_driver_tracking_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_trip_cache_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

/// La hoja del conductor mide lo que su contenido: en cualquier pantalla cabe
/// sin deslizar y el mapa conserva espacio.
const _cliente = TripParty(
  id: 'u1',
  name: 'Ana',
  rating: 5,
  ratingCount: 3,
  address: 'Calle de recogida 123',
  position: Coordinates(4.61, -74.07),
);

const _conductor = TripParty(
  id: 'c1',
  name: 'Juan Carlos Rodríguez',
  plate: 'ABC123',
  rating: 4.87,
  ratingCount: 42,
  address: 'Calle 1',
  position: Coordinates(4.60, -74.08),
);

DriverTripViewModel _buildVm([String estado = SolicitudEstado.enRuta]) {
  final vm = DriverTripViewModel(
    tripId: 'v1',
    driverId: 'c1',
    trips: FakeTripRepository(),
    routes: FakeRouteRepository(),
    externalApps: FakeExternalAppsRepository(),
    users: FakeUserRepository(),
    tracking: FakeDriverTrackingRepository(),
    cache: FakeTripCacheRepository(),
    alerts: FakeTripAlertsRepository(),
    pauses: FakeDriverPauseRepository(),
    penalties: FakePenaltyRepository(),
    chat: TripChatViewModel(
      tripId: 'v1',
      currentUserId: 'c1',
      otherPartyLabel: 'cliente',
      chats: FakeTripChatRepository(),
      alerts: FakeTripAlertsRepository(),
    ),
  );
  vm.trip = Trip(
    id: 'v1',
    status: estado,
    fare: 11000,
    paymentMethod: 'Efectivo',
    client: _cliente,
    driver: _conductor,
    destinationAddress: 'Destino',
    destination: const Coordinates(4.65, -74.05),
  );
  return vm;
}

/// Muestra la pantalla y devuelve lo que tapan la tarjeta y la hoja.
Future<EdgeInsets> _mostrar(
  WidgetTester tester, {
  Size pantalla = const Size(390, 844),
  String estado = SolicitudEstado.enRuta,
  double letra = 1,
}) async {
  tester.view.physicalSize = pantalla;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final vm = _buildVm(estado);
  addTearDown(vm.dispose);
  var tapado = EdgeInsets.zero;
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: pantalla,
          textScaler: TextScaler.linear(letra),
        ),
        child: Scaffold(
          body: TripLayout(
            emergency: const SizedBox(),
            map: (_, covered) {
              tapado = covered;
              return const SizedBox.expand();
            },
            status: DriverTripStatus(vm: vm),
            sheet: DriverTripCard(
              vm: vm,
              onChat: () {},
              onDetails: () {},
              onArrival: () {},
              onEnterCode: () {},
              onFinish: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return tapado;
}

void main() {
  setUpAll(setupFirebaseForTests);

  const pantallas = <String, Size>{
    'pequeña': Size(360, 640),
    'iPhone SE': Size(375, 667),
    'iPhone 14': Size(390, 844),
    'tablet': Size(800, 1280),
  };

  pantallas.forEach((nombre, size) {
    testWidgets('$nombre: la hoja cabe sin deslizar y deja mapa', (
      tester,
    ) async {
      final tapado = await _mostrar(tester, pantalla: size);
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(TripLayout),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scroll.position.maxScrollExtent, 0);
      // La letra de las pruebas es más ancha que la real: es el peor caso.
      expect(size.height - tapado.vertical, greaterThanOrEqualTo(150));
    });
  });

  testWidgets('con la letra del sistema ampliada no se desborda', (
    tester,
  ) async {
    await _mostrar(tester, pantalla: const Size(360, 640), letra: 1.6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recogida: a quién, dónde y chat; sin el cobro', (tester) async {
    await _mostrar(tester, estado: SolicitudEstado.asignado);
    expect(find.text('Recoge a Ana'), findsOneWidget);
    expect(find.text('Calle de recogida 123'), findsOneWidget);
    expect(find.text('Destino'), findsNothing);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Cobras en efectivo'), findsNothing);
  });

  testWidgets('a bordo: destino y cuánto cobrar; sin chat', (tester) async {
    await _mostrar(tester);
    expect(find.text('Lleva a Ana a su destino'), findsOneWidget);
    expect(find.text('Destino'), findsOneWidget);
    expect(find.text('Calle de recogida 123'), findsNothing);
    expect(find.text('Cobras en efectivo'), findsOneWidget);
    expect(find.text(r'$11.000'), findsOneWidget);
    expect(find.text('Chat'), findsNothing);
  });
}
