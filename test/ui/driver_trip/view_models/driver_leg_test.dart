import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/ui/driver_trip/view_models/driver_leg.dart';

/// Cuándo reporta la llegada y cuándo está en el destino.
void main() {
  const target = LatLng(4.65, -74.05);

  test('sin destino vale como llegada; sin el conductor no se sabe', () {
    final leg = DriverLeg();
    expect(leg.isAtDestination(const LatLng(4.6, -74.08), null), isTrue);
    expect(leg.isAtDestination(null, target), isFalse);
    expect(leg.canReportArrival(null, target), isFalse);
  });

  test('la llegada se reporta hasta a 100 m', () {
    final leg = DriverLeg();
    expect(leg.canReportArrival(const LatLng(4.6508, -74.05), target), isTrue);
    expect(leg.canReportArrival(const LatLng(4.6511, -74.05), target), isFalse);
  });

  test('es el destino hasta a 150 m', () {
    final leg = DriverLeg();
    const near = LatLng(4.6512, -74.05), far = LatLng(4.6516, -74.05);
    expect(leg.isAtDestination(near, target), isTrue);
    expect(leg.isAtDestination(far, target), isFalse);
    expect(leg.metersBetween(far, target), closeTo(178, 2));
  });

  test('viaje corto: a 130 m sin haberse movido no es el destino', () {
    const from = LatLng(4.6512, -74.05), beside = LatLng(4.6504, -74.05);
    final leg = DriverLeg()..applyRoute([from, target], from, target);
    expect(leg.isAtDestination(from, target), isFalse);
    leg.measure(beside, target);
    expect(leg.isAtDestination(beside, target), isTrue);
  });

  test('al reabrir la app cerca del destino ya cuenta lo recorrido', () {
    const pickup = LatLng(4.67, -74.05), near = LatLng(4.6511, -74.05);
    final leg = DriverLeg()
      ..applyRoute([near, target], near, target, start: pickup);
    expect(leg.progress, greaterThan(0.9));
    expect(leg.isAtDestination(near, target), isTrue);
  });

  test('avanza con el GPS y al cambiar de tramo no queda nada', () {
    const from = LatLng(4.66, -74.05);
    final leg = DriverLeg();
    expect(leg.needsRoute(target), isTrue);
    leg.applyRoute([from, target], from, target);
    expect(leg.needsRoute(target), isFalse);
    expect(leg.heading.abs() % 360, closeTo(180, 1));
    final whole = leg.distanceMeters!;

    leg.measure(const LatLng(4.655, -74.05), target);
    expect(leg.distanceMeters, closeTo(whole / 2, 10));
    expect(leg.needsRoute(target), isFalse, reason: 'cada ruta se paga');
    expect(leg.offRoute, isFalse);

    leg.measure(const LatLng(4.6502, -74.05), target);
    expect(leg.progress, greaterThan(0.9));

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
