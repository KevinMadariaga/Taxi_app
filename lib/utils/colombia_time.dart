/// La misma fecha con la hora de Colombia (UTC−5), esté como esté el teléfono:
/// así "Hoy" es el mismo día para todos.
DateTime colombiaTime(DateTime date) {
  final d = date.toUtc().subtract(const Duration(hours: 5));
  return DateTime(d.year, d.month, d.day, d.hour, d.minute);
}

/// Al revés: el instante de una fecha y hora de Colombia.
DateTime fromColombiaTime(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day, date.hour + 5, date.minute);

DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
