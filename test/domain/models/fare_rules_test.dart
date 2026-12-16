import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/fare_rules.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';

void main() {
  final dia = DateTime(2026, 9, 19, 12);
  final noche = DateTime(2026, 9, 19, 20);

  test('el sugerido suma los kilómetros y redondea a la centena', () {
    expect(suggestedFare(VehicleType.carro, now: dia), 7000);
    // 7000 + 2,89 × 600 = 8734.
    expect(suggestedFare(VehicleType.carro, distanceKm: 2.89, now: dia), 8700);
    expect(suggestedFare(VehicleType.moto, distanceKm: 4, now: noche), 7000);
  });

  group('minFare', () {
    test('usa la tarifa base diurna entre 06:00 y 18:00', () {
      expect(minFare(VehicleType.carro, now: dia), 7000);
      expect(minFare(VehicleType.moto, now: dia), 3000);
    });

    test('usa la nocturna desde las 18:00 y hasta las 06:00', () {
      expect(minFare(VehicleType.carro, now: noche), 10000);
      expect(minFare(VehicleType.moto, now: noche), 5000);
      expect(
        minFare(VehicleType.carro, now: DateTime(2026, 9, 19, 5, 59)),
        10000,
      );
    });
  });

  group('maxFare', () {
    test('floor no deja el techo por debajo del valor vigente', () {
      // Sin ruta trazada el sugerido sale sin el componente por km, y el
      // techo quedaría por debajo de una oferta que el sistema ya aceptó al
      // crear la solicitud (viaje largo en moto). El techo es anti
      // fat-finger, no un recorte retroactivo.
      expect(
        validateFare('70000', type: VehicleType.moto, now: dia),
        contains('máximo'),
      );
      expect(
        validateFare('70000', type: VehicleType.moto, now: dia, floor: 70000),
        isNull,
      );
    });

    test('es 20x el sugerido y crece con la distancia', () {
      final corto = maxFare(VehicleType.carro, distanceKm: 0, now: dia);
      final largo = maxFare(VehicleType.carro, distanceKm: 10, now: dia);
      expect(corto, 7000 * 20);
      expect(largo, greaterThan(corto));
    });
  });

  group('validateFare', () {
    String? validar(String digits, {VehicleType type = VehicleType.carro}) =>
        validateFare(digits, type: type, distanceKm: 0, now: dia);

    test('rechaza vacío, cero y no numérico', () {
      expect(validar(''), 'Ingresa un valor válido.');
      expect(validar('0'), 'Ingresa un valor válido.');
      expect(validar('abc'), 'Ingresa un valor válido.');
    });

    test('rechaza por debajo del mínimo del vehículo', () {
      expect(validar('1'), contains('mínimo'));
      expect(validar('6999'), contains('carro'));
      expect(validar('2999', type: VehicleType.moto), contains('moto'));
      // Lo que para moto es válido, para carro no.
      expect(validar('3000', type: VehicleType.moto), isNull);
      expect(validar('3000'), isNotNull);
    });

    test('rechaza por encima del techo anti fat-finger', () {
      expect(validar('140001'), contains('máximo'));
    });

    test('acepta un valor en rango, con o sin separadores', () {
      expect(validar('11000'), isNull);
      expect(validar('11.000'), isNull);
      expect(validar('\$ 11.000'), isNull);
    });

    test('el mismo monto pasa de día y falla de noche', () {
      expect(
        validateFare('7000', type: VehicleType.carro, distanceKm: 0, now: dia),
        isNull,
      );
      expect(
        validateFare(
          '7000',
          type: VehicleType.carro,
          distanceKm: 0,
          now: noche,
        ),
        contains('mínimo'),
      );
    });
  });
}
