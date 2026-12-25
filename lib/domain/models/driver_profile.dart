/// Conductor con sesión iniciada, leído de `usuarios/{uid}`.
class DriverProfile {
  const DriverProfile({
    required this.id,
    this.name = '',
    this.photoUrl,
    this.plate,
    this.vehiclePhotoUrl,
    this.vehicleType,
    this.vehicleModel = '',
    this.vehicleColor = '',
    this.isConnected = false,
    this.rating = 0,
    this.ratingCount = 0,
    this.hasPaymentAccounts = false,
  });

  final String id;

  /// Nombre y apellido; vacío si el perfil no lo trae.
  final String name;
  final String? photoUrl;
  final String? plate;
  final String? vehiclePhotoUrl;

  /// `carro` o `moto`; `null` en perfiles viejos sin tipo registrado.
  final String? vehicleType;

  /// Modelo y color, para reconocer el vehículo en la calle.
  final String vehicleModel;
  final String vehicleColor;

  /// El conductor quiere recibir solicitudes (su botón "Conectado").
  final bool isConnected;

  final double rating;
  final int ratingCount;

  /// Registró Nequi o cuenta para que le transfieran.
  final bool hasPaymentAccounts;

  bool get isMoto => vehicleType == 'moto';

  /// El vehículo en uso tiene foto y modelo: sin ellos el servidor no recibe
  /// su tarjeta de propiedad (`vehiculo_incompleto`).
  bool get isVehicleComplete =>
      (vehiclePhotoUrl ?? '').isNotEmpty && vehicleModel.isNotEmpty;

  DriverProfile copyWith({String? name, double? rating, int? ratingCount}) =>
      DriverProfile(
        id: id,
        name: name ?? this.name,
        photoUrl: photoUrl,
        plate: plate,
        vehiclePhotoUrl: vehiclePhotoUrl,
        vehicleType: vehicleType,
        vehicleModel: vehicleModel,
        vehicleColor: vehicleColor,
        isConnected: isConnected,
        rating: rating ?? this.rating,
        ratingCount: ratingCount ?? this.ratingCount,
        hasPaymentAccounts: hasPaymentAccounts,
      );
}
