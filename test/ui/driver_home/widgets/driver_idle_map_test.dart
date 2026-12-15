import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_idle_map.dart';
import 'package:taxi_app/ui/driver_home/widgets/price_tag_icon.dart';

void main() {
  const driver = Coordinates(10, 10);
  OpenTripRequest request(String id, double lat, double lng) => OpenTripRequest(
    id: id,
    clientId: id,
    pickup: Coordinates(lat, lng),
    fare: 9000,
  );

  Future<void> show(WidgetTester tester, List<OpenTripRequest> requests) async {
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: DriverIdleMap(position: driver, requests: requests),
        ),
      ),
    );
    await tester.pump();
  }

  test('la cámara deja ver al conductor y todas las solicitudes', () {
    const size = Size(390, 260);
    final requests = [request('a', 10.02, 10.01), request('b', 9.99, 9.98)];
    final camera = DriverIdleMap.cameraFor(driver, requests, size);
    for (final p in [driver, for (final r in requests) r.pickup]) {
      final o = ProyeccionMercator.pixelOffset(
        center: camera.target,
        point: LatLng(p.latitude, p.longitude),
        zoom: camera.zoom,
      );
      // Con sitio para el valor, que es más grande que su punto.
      expect(o.dx.abs(), lessThanOrEqualTo(size.width / 2 - 50));
      expect(o.dy.abs(), lessThanOrEqualTo(size.height / 2 - 50));
    }
    expect(
      DriverIdleMap.cameraFor(driver, const [], size).target,
      const LatLng(10, 10),
    );
  });

  testWidgets('al moverlo ofrece centrar; una solicitud nueva recentra sola', (
    tester,
  ) async {
    final recenter = find.byTooltip('Centrar el mapa');
    await show(tester, const []);
    expect(recenter, findsNothing);

    await tester.drag(find.byType(GoogleMap), const Offset(0, 80));
    await tester.pump();
    expect(recenter, findsOneWidget);
    await tester.tap(recenter);
    await tester.pump();
    expect(recenter, findsNothing);

    await tester.drag(find.byType(GoogleMap), const Offset(0, 80));
    await tester.pump();
    expect(recenter, findsOneWidget);
    await show(tester, [request('a', 10.01, 10)]);
    expect(recenter, findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('el valor se puede dibujar como marcador', (tester) async {
    final icon = await tester.runAsync(
      () => priceTagIcon(
        '\$9.000',
        background: Colors.white,
        foreground: Colors.black,
        stem: Colors.black,
        devicePixelRatio: 2,
      ),
    );
    expect(icon, isNotNull);
  });
}
