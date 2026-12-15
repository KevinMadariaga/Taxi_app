import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Desliza cada conductor de su posición anterior a la nueva, en vez de
/// saltar. El reloj lo lleva quien la usa: [now] solo tiene que avanzar.
class DriverGlides {
  /// Casi lo que tarda en llegar el siguiente punto: así no se ve parar y
  /// arrancar.
  static const Duration duration = Duration(seconds: 8);

  /// Por encima de esto no venía moviéndose a la vista: aparece en su sitio.
  static const double _maxMeters = 1000;

  /// Por debajo, el rumbo es ruido del GPS.
  static const double _minHeadingMeters = 10;

  final _glides = <String, _Glide>{};

  void update(
    Iterable<ConnectedDriver> drivers, {
    required Duration now,
    bool animate = true,
  }) {
    final ids = <String>{};
    for (final d in drivers) {
      ids.add(d.id);
      final glide = _glides[d.id];
      if (glide == null) {
        _glides[d.id] = _Glide(d.position, d.position, now - duration, 0);
      } else if (glide.to != d.position) {
        // Desde donde se ve ahora, aunque el anterior no haya terminado.
        final from = glide.at(now);
        final meters = from.distanceTo(d.position);
        _glides[d.id] = _Glide(
          animate && meters <= _maxMeters ? from : d.position,
          d.position,
          now,
          meters < _minHeadingMeters
              ? glide.heading
              : ProyeccionMercator.bearingDegrees(
                  LatLng(from.latitude, from.longitude),
                  LatLng(d.position.latitude, d.position.longitude),
                ),
        );
      }
    }
    _glides.removeWhere((id, _) => !ids.contains(id));
  }

  bool isMoving(Duration now) => _glides.values.any((g) => g.isMoving(now));

  /// Dónde dibujarlo y hacia dónde mira (grados desde el norte).
  ({Coordinates position, double heading}) of(
    ConnectedDriver driver,
    Duration now,
  ) {
    final glide = _glides[driver.id];
    return glide == null
        ? (position: driver.position, heading: 0)
        : (position: glide.at(now), heading: glide.heading);
  }
}

class _Glide {
  const _Glide(this.from, this.to, this.start, this.heading);

  final Coordinates from;
  final Coordinates to;
  final Duration start;
  final double heading;

  bool isMoving(Duration now) =>
      from != to && now - start < DriverGlides.duration;

  Coordinates at(Duration now) {
    if (!isMoving(now)) return to;
    final t =
        (now - start).inMilliseconds / DriverGlides.duration.inMilliseconds;
    return Coordinates(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }
}
