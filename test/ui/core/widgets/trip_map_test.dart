import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/ui/core/widgets/trip_map.dart';

void main() {
  const start = LatLng(8.2500, -73.3500);
  const target = LatLng(8.2600, -73.3500);
  const route = [start, LatLng(8.2550, -73.3490), target];

  Future<void> show(
    WidgetTester tester, {
    LatLng? vehicle = start,
    LatLng to = target,
    List<LatLng> path = route,
    double heading = 0,
    bool still = false,
    bool in3d = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: TripMap(
          vehicle: vehicle,
          target: to,
          route: path,
          heading: heading,
          vehicle3d: in3d,
        ),
      ),
    ),
  );

  GoogleMap map(WidgetTester tester) =>
      tester.widget<GoogleMap>(find.byType(GoogleMap));
  Marker vehicleOf(WidgetTester tester) =>
      map(tester).markers.firstWhere((m) => m.markerId.value == 'vehiculo');

  testWidgets('el vehículo avanza y gira suave hasta su posición real', (
    tester,
  ) async {
    await show(tester);
    const next = LatLng(8.2510, -73.3500);
    await show(tester, vehicle: next, heading: 90);
    expect(vehicleOf(tester).position, start);

    await tester.pump(const Duration(milliseconds: 100));
    final halfway = vehicleOf(tester);
    expect(halfway.position.latitude, inExclusiveRange(8.2500, 8.2510));
    expect(halfway.rotation, inExclusiveRange(0, 90));

    await tester.pump(const Duration(seconds: 3));
    expect(vehicleOf(tester).position, next);
    expect(vehicleOf(tester).rotation, 90);
    // Si el reloj siguiera corriendo, la prueba fallaría al cerrar.
  });

  testWidgets('en 3D se voltea según vaya a la izquierda o a la derecha', (
    tester,
  ) async {
    // El mapa nativo no existe en las pruebas: que se quede creándose.
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (_) => Completer<Object?>().future,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      ),
    );

    Future<void> settle() async {
      // Los íconos se dibujan fuera del reloj de la prueba.
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
    }

    await show(tester, heading: 270, still: true, in3d: true);
    await settle();
    final left = vehicleOf(tester).icon;
    expect(vehicleOf(tester).rotation, 270);

    await show(tester, heading: 90, still: true, in3d: true);
    final right = vehicleOf(tester).icon;
    expect(right, isNot(same(left)));

    // Con el mapa al revés, el este queda a la izquierda de la pantalla.
    map(tester).onCameraMove!(
      const CameraPosition(target: start, bearing: 180),
    );
    await tester.pump();
    expect(vehicleOf(tester).icon, same(left));
    await tester.pump(const Duration(seconds: 1));
  });

  test('el lado se conserva al subir o bajar casi recto', () {
    for (final side in [true, false]) {
      expect(TripMap.facesRight(5, 0, current: side), side);
      expect(TripMap.facesRight(175, 0, current: side), side);
      expect(TripMap.facesRight(90, 0, current: side), isTrue);
      expect(TripMap.facesRight(270, 0, current: side), isFalse);
    }
  });

  testWidgets('un salto grande o sin animaciones aparece en su sitio', (
    tester,
  ) async {
    await show(tester);
    const far = LatLng(8.2900, -73.3500);
    await show(tester, vehicle: far);
    expect(vehicleOf(tester).position, far);

    const near = LatLng(8.2901, -73.3500);
    await show(tester, vehicle: near, still: true);
    expect(vehicleOf(tester).position, near);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('sin conductor solo se ve el punto de recogida', (tester) async {
    await show(tester, vehicle: null, path: const []);
    expect(map(tester).markers.single.markerId.value, 'objetivo');
    expect(map(tester).polylines, isEmpty);
  });

  testWidgets('al cambiar de tramo no une el camino viejo con el destino', (
    tester,
  ) async {
    await show(tester);
    expect(map(tester).polylines.single.points.last, target);
    await show(tester, to: const LatLng(8.3000, -73.4000));
    expect(map(tester).polylines.single.points.last, route.last);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('el mapa se centra en lo que dejan libre las tarjetas', (
    tester,
  ) async {
    const covered = EdgeInsets.only(top: 150, bottom: 250);
    await tester.pumpWidget(
      const MaterialApp(
        home: TripMap(
          vehicle: start,
          target: target,
          route: route,
          covered: covered,
        ),
      ),
    );
    expect(map(tester).padding, covered);
    final button = tester.getRect(find.byTooltip('Centrar mapa'));
    expect(button.bottom, lessThanOrEqualTo(600 - 250));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('el mapa es plano: solo queda el botón de centrar', (
    tester,
  ) async {
    await show(tester);
    expect(map(tester).initialCameraPosition.tilt, 0);
    expect(map(tester).tiltGesturesEnabled, isFalse);
    expect(find.byType(IconButton), findsOneWidget);
    expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });
}
