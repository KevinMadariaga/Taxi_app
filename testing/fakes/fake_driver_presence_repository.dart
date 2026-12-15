import 'dart:async';

import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// [DriverPresenceRepository] controlable: [emit] manda una lista nueva.
class FakeDriverPresenceRepository implements DriverPresenceRepository {
  final _controller = StreamController<List<ConnectedDriver>>.broadcast();

  bool get hasListener => _controller.hasListener;

  void emit(List<ConnectedDriver> drivers) => _controller.add(drivers);

  @override
  Stream<List<ConnectedDriver>> watch() => _controller.stream;

  /// Publicaciones del conductor, en orden (`null` = solo señal de vida).
  final published = <Coordinates?>[];

  /// Veces que se quitó del mapa.
  int removals = 0;

  @override
  Future<void> remove(String driverId) async => removals++;

  /// Sin red: la escritura no termina nunca.
  bool offline = false;

  @override
  Future<void> publish(
    String driverId, {
    required String? vehicleType,
    Coordinates? position,
  }) {
    published.add(position);
    return offline ? Completer<void>().future : Future.value();
  }
}
