import 'dart:async';

import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';

/// [DriverPauseRepository] en memoria.
class FakeDriverPauseRepository implements DriverPauseRepository {
  final _pauses = StreamController<DriverPause>.broadcast();
  String? warning;

  void emit(DriverPause pause) => _pauses.add(pause);

  @override
  Stream<DriverPause> watch(String driverId) => _pauses.stream;

  @override
  Future<String?> cancelWarning(String driverId, DateTime now) async => warning;
}
