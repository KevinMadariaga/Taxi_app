import 'dart:math' as math;

import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';

// Reglas del precio del viaje, iguales al pedirlo y al cambiar la oferta
// mientras se busca conductor. `now` es inyectable para los tests.
/// 18:00–06:00 cobra tarifa nocturna.
bool isNightRate({DateTime? now}) {
  final hour = (now ?? DateTime.now()).hour;
  return hour >= 18 || hour < 6;
}

/// Mínimo aceptable: la tarifa base. Por debajo ningún conductor tomaría el
/// viaje, y ofertas de $1 solo molestan a todos los del radio.
int minFare(VehicleType type, {DateTime? now}) =>
    isNightRate(now: now) ? type.basePriceNoche : type.basePriceDia;

/// Precio sugerido: tarifa base más un valor por kilómetro, redondeado a la
/// centena.
int suggestedFare(VehicleType type, {double? distanceKm, DateTime? now}) {
  final total =
      minFare(type, now: now) + ((distanceKm ?? 0) * type.costoPorKm).round();
  return (total / 100).round() * 100;
}

/// Techo contra un cero de más: 20× el sugerido. No acota la negociación.
///
/// [floor] lo sube cuando todavía no hay ruta: sin los kilómetros, el techo
/// podría quedar por debajo de una oferta que ya está en la solicitud.
int maxFare(
  VehicleType type, {
  double? distanceKm,
  DateTime? now,
  int floor = 0,
}) =>
    math.max(suggestedFare(type, distanceKm: distanceKm, now: now) * 20, floor);

/// `null` si [digits] es un valor aceptable; si no, el motivo para mostrar.
/// Acepta separadores de miles.
String? validateFare(
  String digits, {
  required VehicleType type,
  double? distanceKm,
  DateTime? now,
  int floor = 0,
}) {
  final min = minFare(type, now: now);
  final max = maxFare(type, distanceKm: distanceKm, now: now, floor: floor);
  final value = int.tryParse(digits.replaceAll(RegExp(r'[^0-9]'), ''));
  if (value == null || value <= 0) return 'Ingresa un valor válido.';
  if (value < min) {
    return 'El valor mínimo para ${type.label.toLowerCase()} es '
        '\$${formatCurrency(min)}.';
  }
  if (value > max) return 'El valor máximo es \$${formatCurrency(max)}.';
  return null;
}
