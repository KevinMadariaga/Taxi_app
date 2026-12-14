import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/nearby_driver.dart';

/// Presencia en vivo de los conductores (`conductores_conectados/{uid}`).
///
/// La escribe el conductor mientras está conectado y disponible, y se borra
/// al aceptar un viaje: que exista el doc ya significa "disponible ahora".
class ConnectedDriversFirestoreService {
  ConnectedDriversFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  Stream<List<NearbyDriver>> watchAvailable() => _db
      .collection('conductores_conectados')
      .snapshots()
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            if (parsePosition(doc.data()) case final position?)
              NearbyDriver(id: doc.id, position: position),
        ],
      );

  /// Acepta los formatos que han existido: `ubicacion` como `GeoPoint` o
  /// mapa (`lat`/`lng`, `latitude`/`longitude`, `longitud`), o lat/lng en la
  /// raíz del doc.
  static Coordinates? parsePosition(Map<String, dynamic> data) {
    final ubicacion = data['ubicacion'];
    if (ubicacion is GeoPoint) {
      return Coordinates(ubicacion.latitude, ubicacion.longitude);
    }
    Coordinates? fromMap(Map map) {
      final lat = map['lat'] ?? map['latitude'];
      final lng = map['lng'] ?? map['longitude'] ?? map['longitud'];
      return lat is num && lng is num
          ? Coordinates(lat.toDouble(), lng.toDouble())
          : null;
    }

    return (ubicacion is Map ? fromMap(ubicacion) : null) ?? fromMap(data);
  }
}
