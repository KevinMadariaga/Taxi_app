import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/validar_valor_servicio.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';

/// Cómo se presenta cada vehículo en el inicio ("Elige tu vehículo", "Servicios" y la
/// tarjeta de precio).
extension RideServiceInfo on VehicleType {
  String get serviceName => switch (this) {
    VehicleType.carro => 'Carro',
    VehicleType.moto => 'Moto',
  };

  String get serviceDescription => switch (this) {
    VehicleType.carro => 'Carro para ti y tus acompañantes, con más espacio.',
    VehicleType.moto => 'La forma más rápida y económica de moverte.',
  };

  /// Ilustración 512×512 sin fondo (originales en `design_source/`).
  String get serviceImage => switch (this) {
    VehicleType.carro => 'assets/img/carro.png',
    VehicleType.moto => 'assets/img/moto.png',
  };

  /// Tarifa base de ahora (diurna o nocturna): la mínima que se puede
  /// ofrecer. [now] es inyectable para los tests.
  String startingPrice({DateTime? now}) =>
      formatCurrency(valorMinimoPermitido(this, ahora: now));
}

/// 18:00–06:00 cobra tarifa nocturna (mismo corte que `valorMinimoPermitido`).
bool isNightRate({DateTime? now}) {
  final hour = (now ?? DateTime.now()).hour;
  return hour >= 18 || hour < 6;
}
