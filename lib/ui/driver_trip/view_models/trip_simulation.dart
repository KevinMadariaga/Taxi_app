import 'package:taxi_app/data/repositories/driver_tracking/driver_tracking_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Recorrido para probar el movimiento del vehículo en el mapa del cliente sin
/// mover el teléfono. Solo en debug, con
/// `--dart-define=SIMULAR_RECORRIDO_QA=<modo>`: `full` (todo el recorrido y
/// sigue con el GPS), `last` (salta al último punto) o `cliente` (salta al
/// punto de recogida). `SIMULAR_RECORRIDO_PUNTOS=lat,lng;lat,lng` cambia el
/// recorrido.
const tripSimulationMode = String.fromEnvironment('SIMULAR_RECORRIDO_QA');

const _defaultRoute =
    '8.230495,-73.346231;8.230368,-73.346023;8.230235,-73.345940;'
    '8.229924,-73.346086;8.229712,-73.346203;8.229426,-73.346366;'
    '8.229137,-73.346527;8.229038,-73.346581;8.228945,-73.346764;'
    '8.228789,-73.346721;8.228696,-73.346787;8.228616,-73.346910;'
    '8.228571,-73.346853;8.228486,-73.346901;8.228401,-73.346956;'
    '8.228169,-73.347093;8.228033,-73.347067';

Future<void> simulateTrip({
  required TripTracking tracking,
  required Coordinates? Function() target,
  required bool Function() cancelled,
}) async {
  const raw = String.fromEnvironment(
    'SIMULAR_RECORRIDO_PUNTOS',
    defaultValue: _defaultRoute,
  );
  final points = [
    for (final pair in raw.split(';'))
      if (pair.trim().isNotEmpty)
        Coordinates(
          double.parse(pair.split(',')[0].trim()),
          double.parse(pair.split(',')[1].trim()),
        ),
  ];

  switch (tripSimulationMode) {
    case 'full':
      await tracking.stop();
      for (final point in points) {
        if (cancelled()) return;
        await tracking.sendSimulated(point);
        await Future<void>.delayed(const Duration(seconds: 10));
      }
      if (!cancelled()) await tracking.start();
    case 'last':
      await tracking.stop();
      await tracking.sendSimulated(points.last);
    case 'cliente':
      for (var i = 0; i < 20 && target() == null && !cancelled(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      final pickup = target();
      if (pickup == null || cancelled()) return;
      await tracking.stop();
      await tracking.sendSimulated(pickup);
  }
}
