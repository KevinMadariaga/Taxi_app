import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/trip_search/widgets/trip_search_map.dart';

void main() {
  const pickup = Coordinates(10, 10);

  ConnectedDriver driver(String id, double lat, {double lng = 10}) =>
      ConnectedDriver(
        id: id,
        position: Coordinates(lat, lng),
        isMoto: false,
        seenAt: DateTime.now(),
      );

  Future<void> show(
    WidgetTester tester,
    List<ConnectedDriver> drivers, {
    bool disableAnimations = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: TripSearchMap(
          pickup: pickup,
          destination: null,
          route: const [],
          routeLoading: false,
          drivers: drivers,
        ),
      ),
    ),
  );

  Map<String, Marker> markers(WidgetTester tester) => {
    for (final m in tester.widget<GoogleMap>(find.byType(GoogleMap)).markers)
      if (m.markerId.value.startsWith('conductor_'))
        m.markerId.value.substring('conductor_'.length): m,
  };

  testWidgets('muestra conductores hasta 4 km', (tester) async {
    // ~3,6 km y ~4,5 km.
    await show(tester, [driver('cerca', 10.032), driver('lejos', 10.04)]);
    expect(markers(tester).keys, ['cerca']);
  });

  testWidgets('se desliza hacia el punto nuevo mirando a donde va', (
    tester,
  ) async {
    await show(tester, [driver('a', 10.001), driver('quieto', 10.002)]);
    expect(markers(tester)['a']!.rotation, 0);

    // ~110 m al este.
    await show(tester, [
      driver('a', 10.001, lng: 10.001),
      driver('quieto', 10.002),
    ]);
    await tester.pump(const Duration(seconds: 4));
    final halfway = markers(tester)['a']!;
    expect(halfway.position.longitude, closeTo(10.0005, 0.00005));
    expect(halfway.rotation, closeTo(90, 1));
    expect(markers(tester)['quieto']!.position, const LatLng(10.002, 10));

    await tester.pump(const Duration(seconds: 5));
    expect(markers(tester)['a']!.position, const LatLng(10.001, 10.001));
    // Llegó: no queda ningún reloj corriendo (la prueba fallaría al cerrar).
  });

  testWidgets('aunque cambie quién está más cerca, cada uno sigue siendo él', (
    tester,
  ) async {
    await show(tester, [driver('a', 10.001), driver('b', 10.002)]);
    await show(tester, [driver('b', 10.0005), driver('a', 10.001)]);
    await tester.pump(const Duration(seconds: 9));
    expect(markers(tester)['a']!.position.latitude, 10.001);
    expect(markers(tester)['b']!.position.latitude, 10.0005);
  });

  testWidgets('un salto grande o sin animaciones va directo', (tester) async {
    await show(tester, [driver('a', 10.001)]);
    await show(tester, [driver('a', 10.02)]); // ~2 km
    expect(markers(tester)['a']!.position.latitude, 10.02);

    await show(tester, [driver('a', 10.021)], disableAnimations: true);
    expect(markers(tester)['a']!.position.latitude, 10.021);
    // El reintento del encuadre de la cámara.
    await tester.pump(const Duration(milliseconds: 300));
  });
}
