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
    this.membershipActive = false,
    this.membershipExpiresAt,
    this.membershipStartedAt,
    this.membershipDays,
    this.rating = 0,
    this.ratingCount = 0,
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

  /// Marca guardada en el perfil. Para decidir usar [hasMembershipAt]: puede
  /// seguir activa aunque el plazo ya haya vencido.
  final bool membershipActive;
  final DateTime? membershipExpiresAt;
  final DateTime? membershipStartedAt;

  /// Días que contrató.
  final int? membershipDays;

  final double rating;
  final int ratingCount;

  bool get isMoto => vehicleType == 'moto';

  bool hasMembershipAt(DateTime now) =>
      membershipActive && (membershipExpiresAt?.isAfter(now) ?? true);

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
        membershipActive: membershipActive,
        membershipExpiresAt: membershipExpiresAt,
        membershipStartedAt: membershipStartedAt,
        membershipDays: membershipDays,
        rating: rating ?? this.rating,
        ratingCount: ratingCount ?? this.ratingCount,
      );
}
