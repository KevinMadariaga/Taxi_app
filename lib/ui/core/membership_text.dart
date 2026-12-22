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
