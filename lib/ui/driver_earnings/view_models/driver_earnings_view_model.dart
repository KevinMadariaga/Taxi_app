import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/core/completed_trips_view_model.dart';
import 'package:taxi_app/utils/colombia_time.dart';

enum EarningsPeriod {
  day('Día'),
  week('Semana'),
  month('Mes');

  const EarningsPeriod(this.label);

  final String label;
}

/// Franja del día, de [start] a [end] sin incluirla.
enum Shift {
  morning('Mañana', 6, 12),
  afternoon('Tarde', 12, 18),
  night('Noche', 18, 24),
  dawn('Madrugada', 0, 6);

  const Shift(this.label, this.start, this.end);

  final String label;
  final int start;
  final int end;
}

typedef Earnings = ({int trips, double earned});

/// Lo que ha ganado el conductor, por día, semana o mes. Los días son los de
/// Colombia.
class DriverEarningsViewModel extends CompletedTripsViewModel {
  DriverEarningsViewModel({
    required super.auth,
    required super.trips,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(asDriver: true) {
    _day = today;
    _month = today.month;
    _week = _currentWeek ?? 0;
  }

  final DateTime Function() _now;

  DateTime get today => dateOnly(colombiaTime(_now()));

  /// Solo se ve este año; su primera semana puede empezar en diciembre.
  @override
  DateTime? get since {
    final first = DateTime(today.year);
    return fromColombiaTime(_plusDays(first, 1 - first.weekday));
  }

  EarningsPeriod _period = EarningsPeriod.day;
  EarningsPeriod get period => _period;

  late DateTime _day;
  DateTime get day => _day;

  late int _month;

  /// De este año.
  int get month => _month;

  late int _week;

  /// Posición en [weekStarts].
  int get week => _week;

  void setPeriod(EarningsPeriod value) {
    _period = value;
    if (value == EarningsPeriod.week) _week = _currentWeek ?? _week;
    notifyListeners();
  }

  void setDay(DateTime value) {
    _day = dateOnly(value);
    notifyListeners();
  }

  void setMonth(int value) {
    _month = value;
    _week = 0;
    notifyListeners();
  }

  void openWeek(int value) {
    _period = EarningsPeriod.week;
    _week = value;
    notifyListeners();
  }

  /// Los lunes de las semanas que tocan el mes elegido.
  List<DateTime> get weekStarts {
    final first = DateTime(today.year, _month);
    final next = DateTime(today.year, _month + 1);
    return [
      for (
        var start = _plusDays(first, 1 - first.weekday);
        start.isBefore(next);
        start = _plusDays(start, 7)
      )
        start,
    ];
  }

  int? get _currentWeek {
    final index = weekStarts.indexOf(_plusDays(today, 1 - today.weekday));
    return index < 0 ? null : index;
  }

  static DateTime _plusDays(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  Earnings _sum(bool Function(DateTime finished) test) {
    var count = 0;
    var earned = 0.0;
    for (final trip in trips ?? const <Trip>[]) {
      final finished = trip.finishedAt;
      if (finished == null || !test(colombiaTime(finished))) continue;
      count++;
      earned += trip.fare;
    }
    return (trips: count, earned: earned);
  }

  Earnings _between(DateTime from, DateTime to) =>
      _sum((d) => !d.isBefore(from) && d.isBefore(to));

  Earnings onDay(DateTime date) => _between(date, _plusDays(date, 1));

  bool _inMonth(DateTime d) => d.year == today.year && d.month == _month;

  /// Una por semana de [weekStarts], solo con los días del mes elegido: suman
  /// lo del mes.
  List<Earnings> get monthWeeks => [
    for (final start in weekStarts)
      _sum(
        (d) =>
            _inMonth(d) &&
            !d.isBefore(start) &&
            d.isBefore(_plusDays(start, 7)),
      ),
  ];

  /// De lunes a domingo, la semana elegida.
  List<({DateTime date, Earnings earnings})> get weekDays => [
    for (var i = 0; i < 7; i++)
      if (_plusDays(weekStarts[_week], i) case final date)
        (date: date, earnings: onDay(date)),
  ];

  /// El día elegido, por franjas.
  Earnings inShift(Shift shift) => _sum(
    (d) => dateOnly(d) == _day && d.hour >= shift.start && d.hour < shift.end,
  );

  /// La hora del día elegido en que más ganó; `null` si no ganó nada.
  int? get bestHour {
    int? best;
    var most = 0.0;
    for (var hour = 0; hour < 24; hour++) {
      final earned = _sum((d) => dateOnly(d) == _day && d.hour == hour).earned;
      if (earned > most) (best, most) = (hour, earned);
    }
    return best;
  }

  /// Del período que se está mirando.
  Earnings get total => switch (_period) {
    EarningsPeriod.day => onDay(_day),
    EarningsPeriod.week => _between(
      weekStarts[_week],
      _plusDays(weekStarts[_week], 7),
    ),
    EarningsPeriod.month => _sum(_inMonth),
  };
}
