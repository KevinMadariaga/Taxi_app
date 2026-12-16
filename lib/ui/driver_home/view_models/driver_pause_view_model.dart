import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';

/// Cuenta regresiva de la pausa, por cancelaciones o de un administrador. El tiempo sale siempre de
/// la hora de fin contra el reloj, no de un contador propio: si la app estuvo
/// en segundo plano, al volver muestra lo que de verdad falta.
class DriverPauseViewModel extends ChangeNotifier {
  DriverPauseViewModel({
    required DriverPauseRepository pauses,
    required AuthRepository auth,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    final uid = auth.currentUserId;
    if (uid == null) return;
    _sub = pauses.watch(uid).listen((pause) {
      _pause = pause;
      refresh();
    });
  }

  final DateTime Function() _now;

  DriverPause _pause = DriverPause.none;
  Duration remaining = Duration.zero;
  bool get isPaused => remaining > Duration.zero;

  /// La puso un administrador, no las cancelaciones.
  bool get isByAdmin => _pause.byAdmin;

  StreamSubscription<DriverPause>? _sub;
  Timer? _tick;
  bool _disposed = false;

  /// Llamar también al volver a primer plano.
  void refresh() {
    if (_disposed) return;
    remaining = _pause.remaining(_now());
    if (isPaused) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => refresh());
    } else {
      _tick?.cancel();
      _tick = null;
    }
    notifyListeners();
  }

  /// `3 d 4 h`, `5 h 12 min` o `mm:ss`, redondeando hacia arriba el segundo en curso.
  String get remainingText {
    if (remaining.inDays > 0) {
      return '${remaining.inDays} d ${remaining.inHours % 24} h';
    }
    if (remaining.inHours > 0) {
      return '${remaining.inHours} h ${remaining.inMinutes % 60} min';
    }
    final seconds = (remaining.inMilliseconds / 1000).ceil();
    final mm = (seconds ~/ 60).toString().padLeft(2, '0');
    final ss = (seconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _tick?.cancel();
    super.dispose();
  }
}
