import 'package:intl/intl.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/utils/colombia_time.dart';

/// "1 día" / "N días".
String daysText(int days) => days == 1 ? '1 día' : '$days días';

/// "15/01/2027", con la hora de Colombia.
String dateText(DateTime date) =>
    DateFormat('d/MM/yyyy').format(colombiaTime(date));

/// "hace 5 min", "hace 2 h", "hace 3 días".
String agoText(DateTime date, DateTime now) {
  final passed = now.difference(date);
  if (passed.inMinutes < 1) return 'hace un momento';
  if (passed.inHours < 1) return 'hace ${passed.inMinutes} min';
  if (passed.inDays < 1) return 'hace ${passed.inHours} h';
  return 'hace ${daysText(passed.inDays)}';
}

/// "$9.400" (con $0 dice "$0").
String pesos(num value) => '\$${formatCurrency(value)}';

/// "$30.000", o "Gratis".
String amountText(int amount) =>
    amount == 0 ? 'Gratis' : '\$${formatCurrency(amount)}';

const _months = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', //
  'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];

/// "29 dic", o "29 dic 2025" si no es de este año. [date] ya en hora de
/// Colombia.
String shortDayText(DateTime date, DateTime today) =>
    '${date.day} ${_months[date.month - 1]}'
    '${date.year == today.year ? '' : ' ${date.year}'}';

/// "4:12 p. m.".
String hourText(DateTime date) =>
    '${DateFormat('h:mm').format(date)} ${date.hour < 12 ? 'a' : 'p'}. m.';

/// "29 dic, 4:12 p. m.", con la hora de Colombia; vacío sin fecha.
String movementDateText(DateTime? at) {
  if (at == null) return '';
  final date = colombiaTime(at);
  return '${shortDayText(date, colombiaTime(DateTime.now()))}, '
      '${hourText(date)}';
}
