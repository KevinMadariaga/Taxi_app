/// La hora del servidor, calculada con las que trae el viaje. Con el reloj del
/// teléfono adelantado o atrasado, la espera del cliente mostraba otro tiempo
/// que en el teléfono del conductor, y podía acabarse antes.
class ServerClock {
  ServerClock([this._phone = DateTime.now]);

  final DateTime Function() _phone;
  DateTime? _last;

  /// Cuánto va adelantado el teléfono. La menor diferencia vista es la que
  /// menos demora de red lleva.
  Duration? _ahead;

  /// [serverTime]: cuándo escribió el servidor el dato que acaba de llegar.
  void observe(DateTime? serverTime) {
    if (serverTime == null || serverTime == _last) return;
    final first = _last == null;
    _last = serverTime;
    final ahead = _phone().difference(serverTime);
    // Al abrir la pantalla el dato puede ser de hace rato: eso no es un reloj
    // adelantado. Del futuro, en cambio, solo puede ser uno atrasado.
    if (first && !ahead.isNegative) return;
    if (_ahead == null || ahead < _ahead!) _ahead = ahead;
  }

  DateTime now() => _phone().subtract(_ahead ?? Duration.zero);
}
