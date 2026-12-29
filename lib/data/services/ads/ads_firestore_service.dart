import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:taxi_app/core/services/image_upload_service.dart';
import 'package:taxi_app/data/services/admin_content/admin_content.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/promotion.dart';

/// `anuncios` en Firestore y sus imágenes. Las imágenes van a la carpeta del
/// propio admin (`usuarios/{uid}/...`): `storage.rules` ya deja que el dueño
/// escriba ahí y que cualquiera con sesión las lea.
class AdsFirestoreService {
  AdsFirestoreService({
    FirebaseFirestore? firestore,
    String? Function()? currentUid,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _uid = currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid);

  final FirebaseFirestore _db;
  final String? Function() _uid;

  // Perezoso: el carrusel solo lee Firestore; Storage se toca al subir o
  // borrar una imagen.
  late final _images = ImageUploadService();

  CollectionReference<Map<String, dynamic>> get _ads =>
      _db.collection('anuncios');

  Stream<List<Ad>> watch() => _ads
      .orderBy('creadoEn', descending: true)
      .limit(30)
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs) ?parse(d.id, d.data(), uid: _uid),
        ],
      );

  /// `null` sin imagen: no hay nada que mostrar.
  static Ad? parse(
    String id,
    Map<String, dynamic> data, {
    String? Function()? uid,
  }) {
    final url = '${data['imagenUrl'] ?? ''}';
    if (url.isEmpty) return null;
    final expiry = readExpiry(data, uid);
    return Ad(
      id: id,
      imageUrl: url,
      // Recién creado y aún sin hora del servidor: ahora.
      createdAt: (data['creadoEn'] as Timestamp?)?.toDate() ?? DateTime.now(),
      expiresAt: expiry.expiresAt,
      testers: expiry.testers,
      forMe: expiry.forMe,
      // Sin el campo es de antes: solo clientes.
      audience: data['publico'] == null
          ? PromotionAudience.clients
          : PromotionAudience.from(data['publico']),
      title: '${data['titulo'] ?? ''}',
      detail: '${data['detalle'] ?? ''}',
      whatsapp: '${data['whatsapp'] ?? ''}',
      instagram: '${data['instagram'] ?? ''}',
      place: _place(data['ubicacion']),
    );
  }

  /// Nítida a su ancho completo y liviana para quien la baja con datos.
  Future<String> _upload(Uint8List image) => uploadAdminImage(
    _images,
    image,
    uid: _uid() ?? '',
    prefix: 'anuncio',
    aspectRatio: adAspectRatio,
    widths: const [1500, 1350, 1200, 1080],
    maxBytes: 350 * 1024,
  );

  static AdPlace? _place(Object? data) => switch (data) {
    {'lat': final num lat, 'lng': final num lng} => (
      position: Coordinates(lat.toDouble(), lng.toDouble()),
      address: '${data['direccion'] ?? ''}',
    ),
    _ => null,
  };

  static Map<String, Object>? _placeData(AdPlace? place) => place == null
      ? null
      : {
          'lat': place.position.latitude,
          'lng': place.position.longitude,
          'direccion': place.address,
        };

  static DateTime? _expiry(int? days) => days == null || days == 0
      ? null
      : DateTime.now().add(Duration(days: days));

  /// [days] `null` o `0`: sin vencimiento.
  Future<void> create(
    Uint8List image,
    AdText text, {
    int? days,
    List<String> testers = const [],
    PromotionAudience audience = PromotionAudience.clients,
  }) async {
    final url = await _upload(image);
    await _ads.add({
      'imagenUrl': url,
      'titulo': text.title,
      'detalle': text.detail,
      'whatsapp': text.whatsapp,
      'instagram': text.instagram,
      'ubicacion': _placeData(text.place),
      'creadoPor': _uid(),
      'creadoEn': FieldValue.serverTimestamp(),
      'publico': audience.value,
      ...testableExpiry(
        _expiry(days),
        testers,
        hidden: audience == PromotionAudience.drivers,
      ),
    });
  }

  /// [days] `null` deja el vencimiento como estaba; `0` lo quita.
  Future<void> update(
    Ad ad,
    AdText text, {
    int? days,
    Uint8List? newImage,
    List<String> testers = const [],
    PromotionAudience audience = PromotionAudience.clients,
  }) async {
    final url = newImage == null ? ad.imageUrl : await _upload(newImage);
    await _ads.doc(ad.id).update({
      'imagenUrl': url,
      'titulo': text.title,
      'detalle': text.detail,
      'whatsapp': text.whatsapp,
      'instagram': text.instagram,
      'ubicacion': _placeData(text.place),
      'publico': audience.value,
      ...testableExpiry(
        days == null ? ad.expiresAt : _expiry(days),
        testers,
        hidden: audience == PromotionAudience.drivers,
        editing: true,
      ),
      'editadoEn': FieldValue.serverTimestamp(),
    });
    if (url != ad.imageUrl) await _images.deleteByUrl(ad.imageUrl);
  }

  Future<void> delete(Ad ad) async {
    await _ads.doc(ad.id).delete();
    // Si la subió otro admin, Storage no deja borrarla y queda huérfana (no
    // se ve en ningún lado).
    await _images.deleteByUrl(ad.imageUrl);
  }
}
