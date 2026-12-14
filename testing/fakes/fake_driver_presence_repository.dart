import 'dart:async';

import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';

/// [DriverPresenceRepository] controlable: [emit] manda una lista nueva.
class FakeDriverPresenceRepository implements DriverPresenceRepository {
  final _controller = StreamController<List<ConnectedDriver>>.broadcast();

  bool get hasListener => _controller.hasListener;

  void emit(List<ConnectedDriver> drivers) => _controller.add(drivers);

  @override
  Stream<List<ConnectedDriver>> watch() => _controller.stream;
}
