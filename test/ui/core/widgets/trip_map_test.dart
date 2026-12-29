import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/ui/core/widgets/leg_camera.dart';
import 'package:taxi_app/ui/core/widgets/trip_map.dart';

class _Controller extends Fake implements GoogleMapController {
  int moves = 0;

  @override
  Future<void> animateCamera(CameraUpdate update, {Duration? duration}) async =>
      moves++;
}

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

  test(
    'para el cliente la recogida queda en el centro y el conductor cabe',
    () {
      const size = Size(390, 500);
      // El conductor llega dando un rodeo por un costado.
      for (final driver in const [start, LatLng(8.2600, -73.3420)]) {
        final camera = legCamera(
          [driver, target],
          from: driver,
          to: target,
          size: size,
          bearing: 0,
          centerTarget: true,
        );
        expect(camera.target, target);
        final offset = ProyeccionMercator.pixelOffset(
          center: target,
          point: driver,
          zoom: camera.zoom,
        );
        expect(offset.dx.abs(), lessThan(size.width / 2));
        expect(offset.dy.abs(), lessThan(size.height / 2));
      }
    },
  );

  test('el mapa del cliente no se aleja cuando el conductor llega', () {
    double zoom(LatLng driver) => legCamera(
      [driver, target],
      from: driver,
      to: target,
      size: const Size(390, 500),
      bearing: 180,
      centerTarget: true,
    ).zoom;
    final near = zoom(LatLng(target.latitude - 0.00002, target.longitude));
    expect(TripMap.needsZoom(near, zoom(target)), isFalse);
  });

  testWidgets('el cliente ve venir al conductor desde arriba', (tester) async {
    // El conductor está al sur: para el cliente, el sur queda arriba.
    for (final (client, up) in [(true, 180.0), (false, 0.0)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: TripMap(
            key: ValueKey(client),
            vehicle: start,
            target: target,
            route: route,
            centerTarget: client,
          ),
        ),
      );
      final camera = map(tester).initialCameraPosition;
      expect(camera.bearing, closeTo(up, 0.01));
      expect(camera.target, client ? target : start);
    }
    await tester.pump(const Duration(seconds: 1));
  });

  test('el mapa del cliente espera quieto mientras el conductor avanza', () {
    expect(TripMap.needsZoom(15, 15.6), isFalse);
    expect(TripMap.needsZoom(15, 16.1), isTrue);
    // Se va a salir de la vista.
    expect(TripMap.needsZoom(15, 14.7), isTrue);
  });

  test('la cámara sigue más de cerca al llegar', () {
    LatLng south(double meters) =>
        LatLng(target.latitude - meters / 111320, target.longitude);
    expect(TripMap.followMeters(south(2000), target), 80);
    expect(TripMap.followMeters(south(90), target), closeTo(30, 1));
    expect(TripMap.followMeters(target, target), 15);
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

  testWidgets('al empezar el tramo al destino la cámara lo muestra, aunque '
      'hubiera movido el mapa en la recogida', (tester) async {
    await show(tester);
    final controller = _Controller();
    map(tester).onMapCreated!(controller);
    await tester.pump(const Duration(seconds: 1));
    expect(controller.moves, 1);

    await tester.drag(find.byType(TripMap), const Offset(80, 0));
    const ahead = LatLng(8.2550, -73.3500);
    await show(tester, vehicle: ahead);
    await tester.pump(const Duration(seconds: 3));
    expect(controller.moves, 1, reason: 'lo movió: no se le quita');

    await show(tester, vehicle: ahead, to: const LatLng(8.3000, -73.4000));
    await tester.pump(const Duration(seconds: 1));
    expect(controller.moves, 2);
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
