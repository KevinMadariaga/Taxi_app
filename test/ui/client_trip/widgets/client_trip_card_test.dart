import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taxi_app/ui/client_trip/view_models/client_trip_view_model.dart';
import 'package:taxi_app/ui/client_trip/widgets/client_trip_card.dart';
import 'package:taxi_app/ui/client_trip/widgets/driver_vehicle_info.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';

import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';

import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_cache_repository.dart';
import '../../../../testing/fakes/fake_trip_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';

/// La hoja del cliente mide lo que su contenido: en cualquier pantalla cabe sin
/// deslizar y el mapa conserva espacio entre ella y la tarjeta del tiempo.
const _conductor = TripParty(
  id: 'c1',
  name: 'Juan Carlos Rodríguez',
  plate: 'ABC123',
  rating: 4.87,
  ratingCount: 42,
  address: 'Calle 1',
  position: Coordinates(4.60, -74.08),
);

const _cliente = TripParty(
  id: 'u1',
  name: 'Ana',
  rating: 5,
  ratingCount: 3,
  address: 'Calle 2',
  position: Coordinates(4.61, -74.07),
);

ClientTripViewModel _buildVm([
  String estado = SolicitudEstado.asignado,
  bool moto = false,
]) {
  final vm = ClientTripViewModel(
    tripId: 'v1',
    trips: FakeTripRepository(),
    routes: FakeRouteRepository(),
    cache: FakeTripCacheRepository(),
    alerts: FakeTripAlertsRepository(),
    externalApps: FakeExternalAppsRepository(),
    penalties: FakePenaltyRepository(),
    location: FakeLocationRepository(),
    chat: TripChatViewModel(
      tripId: 'v1',
      currentUserId: 'u1',
      otherPartyLabel: 'conductor',
      chats: FakeTripChatRepository(),
      alerts: FakeTripAlertsRepository(),
    ),
  );
  vm.trip = Trip(
    id: 'v1',
    status: estado,
    isMoto: moto,
    client: _cliente,
    driver: _conductor,
    destinationAddress: 'Cl. 7 # 29-14',
    destination: const Coordinates(4.65, -74.05),
  );
  return vm;
}

const _codigo = '4827';

/// Muestra la pantalla y devuelve lo que tapan la tarjeta y la hoja.
Future<EdgeInsets> _mostrar(
  WidgetTester tester, {
  Size pantalla = const Size(390, 844),
  String estado = SolicitudEstado.asignado,
  String? codigo,
  double letra = 1,
  bool moto = false,
}) async {
  tester.view.physicalSize = pantalla;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final vm = _buildVm(estado, moto)..pickupCode = codigo;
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
            status: ClientTripStatus(vm: vm),
            sheet: ClientTripCard(vm: vm, onChat: () {}, onHelp: () {}),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return tapado;
}

void main() {
  const pantallas = <String, Size>{
    'pequeña': Size(360, 640),
    'iPhone SE': Size(375, 667),
    'iPhone 14': Size(390, 844),
    'tablet': Size(800, 1280),
  };

  pantallas.forEach((nombre, size) {
    testWidgets('$nombre: con el código cabe sin deslizar y deja mapa', (
      tester,
    ) async {
      final tapado = await _mostrar(
        tester,
        pantalla: size,
        estado: SolicitudEstado.enCamino,
        codigo: _codigo,
      );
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

  testWidgets('esperando: cuánto falta, chat y ayuda', (tester) async {
    await _mostrar(tester);
    expect(find.text('Tu conductor llega en'), findsOneWidget);
    expect(find.text('Calculando…'), findsOneWidget);
    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Ayuda'), findsOneWidget);
  });

  testWidgets('dibuja el carro o la moto que viene, y en ruta ya no', (
    tester,
  ) async {
    await _mostrar(tester);
    expect(find.bySemanticsLabel('Carro'), findsOneWidget);
    await _mostrar(tester, moto: true);
    expect(find.bySemanticsLabel('Moto'), findsOneWidget);
    expect(find.bySemanticsLabel('Carro'), findsNothing);
    await _mostrar(tester, estado: SolicitudEstado.enRuta);
    expect(find.bySemanticsLabel('Carro'), findsNothing);
  });

  testWidgets('con foto del vehículo la pide; si no carga, deja el dibujo', (
    tester,
  ) async {
    const url = 'https://ejemplo.com/carro.webp';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DriverVehicleInfo(
            name: 'Juan',
            photoUrl: '',
            plate: 'ABC123',
            rating: 5,
            vehiclePhotoUrl: url,
            isMoto: false,
          ),
        ),
      ),
    );
    final photo = tester
        .widgetList<Image>(find.byType(Image))
        .map((i) => i.image)
        .whereType<ResizeImage>()
        .map((r) => r.imageProvider)
        .whereType<NetworkImage>()
        .single;
    expect(photo.url, url);
    // En las pruebas la red responde 400.
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Carro')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('llegó: avisa con el nombre y muestra el código', (tester) async {
    await _mostrar(tester, estado: SolicitudEstado.enCamino, codigo: _codigo);
    expect(find.text('Juan ya llegó por ti'), findsOneWidget);
    expect(find.text('Tu código de este viaje'), findsOneWidget);
    expect(find.text('Calculando…'), findsNothing);
  });

  testWidgets('en ruta: tiempo, distancia y avance hasta el destino', (
    tester,
  ) async {
    final vm = _buildVm(SolicitudEstado.enRuta)
      ..distanceMeters = 2600
      ..eta = const Duration(minutes: 6);
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ClientTripStatus(vm: vm)),
      ),
    );
    expect(find.text('Llegas a tu destino en'), findsOneWidget);
    expect(find.text('6 min'), findsOneWidget);
    expect(find.text('Que tengas buen viaje'), findsNothing);
  });

  testWidgets('en ruta: destino y ayuda, sin chat', (tester) async {
    await _mostrar(tester, estado: SolicitudEstado.enRuta);
    expect(find.text('Vas hacia tu destino'), findsOneWidget);
    expect(find.text('Que tengas buen viaje'), findsOneWidget);
    expect(find.text('Calculando…'), findsNothing);
    expect(find.text('Cl. 7 # 29-14'), findsOneWidget);
    expect(find.text('Ayuda'), findsOneWidget);
    expect(find.text('Chat'), findsNothing);
  });
}
