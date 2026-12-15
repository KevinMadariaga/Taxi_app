import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/ui/driver_trip/view_models/driver_leg.dart';

/// Cuándo puede el conductor terminar (y cobrar) el viaje.
void main() {
  group('canFinishWith', () {
    bool can({
      required double meters,
      Duration? eta,
      double progress = 0,
      bool measurable = false,
    }) => DriverLeg.canFinishWith(
      distance: meters,
      eta: eta,
      progress: progress,
      measurable: measurable,
    );
    const short = Duration(minutes: 3);

    test('lejos: bloqueado, con o sin tiempo calculado', () {
      expect(can(meters: 4000), isFalse);
      expect(can(meters: 4000, eta: const Duration(minutes: 12)), isFalse);
    });

    test('poco tiempo: solo con buena parte del tramo recorrida', () {
      expect(
        can(meters: 4000, eta: short, progress: 0.05, measurable: true),
        isFalse,
      );
      expect(
        can(meters: 900, eta: short, progress: 0.82, measurable: true),
        isTrue,
      );
    });

    test('dentro del radio: en un viaje corto también exige avance', () {
      expect(can(meters: 45, progress: 0.95, measurable: true), isTrue);
      expect(can(meters: 45, progress: 0.4, measurable: true), isFalse);
    });

    test('avance no medible: decide solo el radio, nunca el tiempo', () {
      expect(can(meters: 45), isTrue);
      expect(can(meters: 4000), isFalse);
      expect(can(meters: 4000, eta: const Duration(minutes: 1)), isFalse);
    });
  });

  const target = LatLng(4.65, -74.05);

  test('sin destino se puede terminar; sin conductor hay que esperar', () {
    final leg = DriverLeg();
    expect(leg.canFinish(const LatLng(4.6, -74.08), null), isTrue);
    expect(leg.canFinish(null, target), isFalse);
    expect(leg.canReportArrival(null, target), isFalse);
  });

  test('la llegada se reporta a menos de 50 m', () {
    final leg = DriverLeg();
    expect(leg.canReportArrival(const LatLng(4.6503, -74.05), target), isTrue);
    expect(leg.canReportArrival(const LatLng(4.6506, -74.05), target), isFalse);
  });

  test('tramo corto (app reabierta junto al destino): manda la cercanía', () {
    const from = LatLng(4.6503, -74.05);
    final leg = DriverLeg()..applyRoute([from, target], from, target);
    expect(leg.progress, 0);
    expect(leg.canFinish(from, target), isTrue);
  });

  test('avanza con el GPS y al cambiar de tramo no queda nada', () {
    const from = LatLng(4.66, -74.05);
    final leg = DriverLeg();
    expect(leg.needsRoute(target), isTrue);
    leg.applyRoute([from, target], from, target);
    expect(leg.canFinish(from, target), isFalse);
    expect(leg.needsRoute(target), isFalse);
    expect(leg.heading.abs() % 360, closeTo(180, 1));
    final whole = leg.distanceMeters!;

    leg.measure(const LatLng(4.655, -74.05), target);
    expect(leg.distanceMeters, closeTo(whole / 2, 10));
    expect(leg.needsRoute(target), isFalse, reason: 'cada ruta se paga');
    expect(leg.offRoute, isFalse);

    leg.measure(const LatLng(4.6502, -74.05), target);
    expect(leg.progress, greaterThan(0.9));
    expect(leg.canFinish(const LatLng(4.6502, -74.05), target), isTrue);

    leg.reset();
    expect(leg.eta, isNull);
    expect(leg.route, isEmpty);
    expect(leg.progress, 0);
    expect(leg.needsRoute(target), isTrue);
  });

  test('desvío: marca que hace falta otra ruta y conserva la anterior', () {
    const from = LatLng(4.66, -74.05);
    final leg = DriverLeg()..applyRoute([from, target], from, target);
    final before = leg.distanceMeters;
    const away = LatLng(4.658, -74.049);
    leg.measure(away, target);
    expect(leg.offRoute, isTrue);
    expect(leg.distanceMeters, before);

    leg.applyRoute([away, target], away, target);
    expect(leg.offRoute, isFalse);
    expect(leg.distanceMeters, lessThan(before!));
  });

  test('un salto largo por el mismo camino también pide ruta', () {
    const far = LatLng(4.70, -74.05);
    final leg = DriverLeg()..applyRoute([far, target], far, target);
    leg.measure(const LatLng(4.66, -74.05), target);
    expect(leg.offRoute, isTrue);
  });

  test('quieto lejos del inicio de la ruta no pide otra sin parar', () {
    const parking = LatLng(4.66, -74.051);
    final leg = DriverLeg()
      ..applyRoute([const LatLng(4.66, -74.05), target], parking, target);
    leg.measure(const LatLng(4.66005, -74.051), target);
    expect(leg.offRoute, isFalse);
    leg.measure(const LatLng(4.6605, -74.051), target);
    expect(leg.offRoute, isTrue);
  });
}
