import 'dart:async';

import 'package:taxi_app/domain/models/waiting_countdown.dart';

/// La espera del cliente en el punto de recogida: la cuenta atrás y si se
/// muestra su hoja o la del código.
class PickupWait {
  PickupWait({
    required this.onChange,
    required this.onTimeout,
    required this.now,
  });

  final void Function() onChange;

  /// El cliente no confirmó a tiempo.
  final void Function() onTimeout;
  final DateTime Function() now;

  bool visible = false;

  /// El cliente confirmó que va en camino: se puede pedir el código.
  bool clientReady = false;
  int secondsLeft = 180;

  /// Con la hoja del código abierta, la de la espera no puede volver sola: la
  /// taparía, y no se deja cerrar.
  bool enteringCode = false;

  Timer? _timer;

  /// [since] es la hora del servidor: quien reabre la pantalla ve lo que de
  /// verdad queda.
  void start(DateTime? since) {
    if (visible || enteringCode) return;
    secondsLeft = waitingSecondsLeft(since: since, now: now());
    _show();
  }

  /// Corrige con cada cambio del viaje lo que se atrase el reloj local.
  void sync(DateTime? since) {
    if (!visible || clientReady) return;
    secondsLeft = waitingSecondsLeft(since: since, now: now());
    // Se dio más tiempo justo al llegar a cero, o no se pudo cancelar sin red.
    _startTimer();
  }

  void confirm() {
    if (!visible && !enteringCode) _show();
    clientReady = true;
    _stopTimer();
    onChange();
  }

  void openCode() {
    enteringCode = true;
    visible = false;
    _stopTimer();
    onChange();
  }

  /// Se cerró la hoja del código. Con [stillWaiting] vuelve la de la espera,
  /// con el tiempo que quedaba: si no, no habría cómo reintentar.
  void closeCode({required bool stillWaiting}) {
    if (!enteringCode) return;
    enteringCode = false;
    if (stillWaiting) {
      final ready = clientReady;
      _show();
      if (ready) confirm();
    }
    onChange();
  }

  void close() {
    if (!visible && _timer == null) return;
    visible = false;
    clientReady = false;
    _stopTimer();
    onChange();
  }

  void dispose() => _stopTimer();

  void _show() {
    visible = true;
    clientReady = false;
    _stopTimer();
    _startTimer();
    onChange();
  }

  void _startTimer() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (secondsLeft > 0) {
        secondsLeft--;
      } else {
        _stopTimer();
        onTimeout();
      }
      onChange();
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }
}
