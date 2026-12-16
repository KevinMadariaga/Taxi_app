import 'package:intl/intl.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/utils/colombia_time.dart';

/// "1 día" / "N días".
String daysText(int days) => days == 1 ? '1 día' : '$days días';

/// "15/01/2027", con la hora de Colombia.
String dateText(DateTime date) =>
    DateFormat('d/MM/yyyy').format(colombiaTime(date));

/// [daysLeft] viene de `ManagedUser.membershipDaysLeft`.
String expiryText(int daysLeft) => switch (daysLeft) {
  0 => 'Vence hoy',
  1 => 'Vence mañana',
  -1 => 'Venció ayer',
  > 0 => 'Vence en $daysLeft días',
  _ => 'Venció hace ${-daysLeft} días',
};

/// En qué va la membresía de un conductor.
String membershipText(ManagedUser user, DateTime now) {
  final driver = user.profile.driver;
  final daysLeft = user.membershipDaysLeft(now);
  if (driver.hasMembershipAt(now)) {
    return daysLeft == null ? 'Activa' : expiryText(daysLeft);
  }
  if (daysLeft == null) return 'Sin membresía';
  // La quitó un administrador antes de tiempo, o venció hace unas horas.
  if (driver.membershipExpiresAt!.isAfter(now)) return 'Revocada';
  return daysLeft == 0 ? 'Venció hoy' : expiryText(daysLeft);
}

/// "hace 5 min", "hace 2 h", "hace 3 días".
String agoText(DateTime date, DateTime now) {
  final passed = now.difference(date);
  if (passed.inMinutes < 1) return 'hace un momento';
  if (passed.inHours < 1) return 'hace ${passed.inMinutes} min';
  if (passed.inDays < 1) return 'hace ${passed.inHours} h';
  return 'hace ${daysText(passed.inDays)}';
}

/// "$30.000", o "Gratis".
String amountText(int amount) =>
    amount == 0 ? 'Gratis' : '\$${formatCurrency(amount)}';
