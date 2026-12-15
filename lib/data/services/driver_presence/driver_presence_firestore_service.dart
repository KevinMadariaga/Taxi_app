import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Escritura de `conductores_conectados/{uid}`.
class DriverPresenceFirestoreService {
  DriverPresenceFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// `tipoVehiculo` va aquí porque el cliente no puede leer el perfil de otro.
  Future<void> publish(
    String driverId, {
    required String? vehicleType,
    Coordinates? position,
  }) => _db.collection('conductores_conectados').doc(driverId).set({
    if (position != null)
      'ubicacion': {'lat': position.latitude, 'lng': position.longitude},
    'tipoVehiculo': vehicleType ?? '',
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  Future<void> remove(String driverId) =>
      _db.collection('conductores_conectados').doc(driverId).delete();
}
