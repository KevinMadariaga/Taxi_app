import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';

/// `usuarios/{uid}/favoritos`.
class FavoritePlacesFirestoreService {
  FavoritePlacesFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  static const _type = 'Favorito';

  CollectionReference<Map<String, dynamic>> _ref(String uid) =>
      _db.collection('usuarios').doc(uid).collection('favoritos');

  /// Más recientes primero. Con [onlyFavorites], sin los que tienen otro tipo.
  ///
  /// Filtro y orden van aquí y no en la consulta: un `where('tipo')` dejaría
  /// fuera los documentos viejos sin ese campo.
  Future<List<FavoritePlace>> getAll(
    String uid, {
    bool onlyFavorites = false,
  }) async {
    final docs = [
      for (final doc in (await _ref(uid).get()).docs)
        if (!onlyFavorites ||
            doc.data()['tipo'] == null ||
            doc.data()['tipo'] == _type)
          doc,
    ]..sort(_newestFirst);
    return docs.map(_parse).toList();
  }

  /// Uno recién creado no tiene `createdAt` hasta que el servidor confirma:
  /// es el más reciente, no el más viejo.
  static int _newestFirst(
    QueryDocumentSnapshot<Map<String, dynamic>> a,
    QueryDocumentSnapshot<Map<String, dynamic>> b,
  ) {
    final ta = a.data()['createdAt'] as Timestamp?;
    final tb = b.data()['createdAt'] as Timestamp?;
    if (ta == null || tb == null) return ta == tb ? 0 : (ta == null ? -1 : 1);
    return tb.compareTo(ta);
  }

  static FavoritePlace _parse(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final point = data['ubicacion'] as GeoPoint?;
    final name = (data['nombre'] ?? '') as String;
    final address = (data['direccion'] ?? '') as String;
    return FavoritePlace(
      id: doc.id,
      name: name,
      address: address.isEmpty ? name : address,
      position: point == null
          ? null
          : Coordinates(point.latitude, point.longitude),
    );
  }

  /// Devuelve el id del favorito creado.
  Future<String> add(
    String uid, {
    required String name,
    required String address,
    required Coordinates position,
  }) async {
    final doc = await _ref(uid).add({
      'userId': uid,
      'nombre': name,
      'direccion': address,
      'ubicacion': GeoPoint(position.latitude, position.longitude),
      'createdAt': FieldValue.serverTimestamp(),
      'tipo': _type,
    });
    return doc.id;
  }

  Future<void> remove(String uid, String id) => _ref(uid).doc(id).delete();
}
