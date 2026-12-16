/// Vehículo registrado por un conductor.
class Vehicle {
  const Vehicle({
    required this.type,
    this.photoUrl = '',
    this.plate = '',
    this.model = '',
    this.color = '',
  });

  /// `carro` o `moto`; vacío en perfiles viejos sin tipo registrado.
  final String type;
  final String photoUrl;
  final String plate;
  final String model;
  final String color;

  bool get isMoto => type.toLowerCase() == 'moto';

  String get label => switch (type.toLowerCase()) {
    'moto' => 'Moto',
    'carro' => 'Carro',
    '' => 'Vehículo',
    _ => type,
  };
}
