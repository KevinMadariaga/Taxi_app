import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taxi_app/caracteristicas/viaje_cliente/presentacion/viewmodels/viaje_cliente_viewmodel.dart';
import 'package:taxi_app/caracteristicas/viaje_cliente/presentacion/widgets/trip_info_card/trip_info_card.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';

import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';

import '../testing/fakes/fake_route_repository.dart';
import '../testing/fakes/fake_trip_alerts_repository.dart';
import '../testing/fakes/fake_trip_chat_repository.dart';
import '../testing/fakes/fake_trip_repository.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'test_helpers/firebase_test_setup.dart';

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

ViajeClienteViewModel _buildVm([String estado = SolicitudEstado.asignado]) {
  final vm = ViajeClienteViewModel(
    viajeId: 'v1',
    clienteId: 'u1',
    trips: FakeTripRepository(),
    routes: FakeRouteRepository(),
    chat: TripChatViewModel(
      tripId: 'v1',
      currentUserId: 'u1',
      otherPartyLabel: 'conductor',
      chats: FakeTripChatRepository(),
      alerts: FakeTripAlertsRepository(),
    ),
  );
  vm.viaje = Trip(
    id: 'v1',
    status: estado,
    client: _cliente,
    driver: _conductor,
    destinationAddress: 'Cl. 7 # 29-14',
    destination: const Coordinates(4.65, -74.05),
  );
  return vm;
}

const _codigo = PickupCode(code: '4827');

/// Muestra la pantalla y devuelve lo que tapan la tarjeta y la hoja.
Future<EdgeInsets> _mostrar(
  WidgetTester tester, {
  Size pantalla = const Size(390, 844),
  String estado = SolicitudEstado.asignado,
  PickupCode? codigo,
  double letra = 1,
}) async {
  tester.view.physicalSize = pantalla;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  // Sin `vm.dispose()`: usa el plugin nativo de notificaciones. Acá el VM no
  // se suscribe a nada, así que no hay nada que liberar.
  final vm = _buildVm(estado);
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
            status: TripInfoStatus(vm: vm, codigoVerificacion: codigo),
            sheet: TripInfoCard(
              vm: vm,
              onChat: () {},
              onHelp: () {},
              codigoVerificacion: codigo,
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

  testWidgets('llegó: avisa con el nombre y muestra el código', (tester) async {
    await _mostrar(tester, estado: SolicitudEstado.enCamino, codigo: _codigo);
    expect(find.text('Juan ya llegó por ti'), findsOneWidget);
    expect(find.text('Tu código de este viaje'), findsOneWidget);
    expect(find.text('Calculando…'), findsNothing);
  });

  testWidgets('en ruta: destino y ayuda, sin chat', (tester) async {
    await _mostrar(tester, estado: SolicitudEstado.enRuta);
    expect(find.text('Vas hacia tu destino'), findsOneWidget);
    expect(find.text('Cl. 7 # 29-14'), findsOneWidget);
    expect(find.text('Ayuda'), findsOneWidget);
    expect(find.text('Chat'), findsNothing);
  });
}
