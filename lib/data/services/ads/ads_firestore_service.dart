import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:taxi_app/core/services/image_upload_service.dart';
import 'package:taxi_app/data/services/admin_content/admin_content.dart';
import 'package:taxi_app/domain/models/ad.dart';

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
      .map((snap) => [for (final d in snap.docs) ?parse(d.id, d.data())]);

  /// `null` sin imagen: no hay nada que mostrar.
  static Ad? parse(String id, Map<String, dynamic> data) {
    final url = '${data['imagenUrl'] ?? ''}';
    if (url.isEmpty) return null;
    return Ad(
      id: id,
      imageUrl: url,
      // Recién creado y aún sin hora del servidor: ahora.
      createdAt: (data['creadoEn'] as Timestamp?)?.toDate() ?? DateTime.now(),
      expiresAt: (data['venceEn'] as Timestamp?)?.toDate(),
      title: '${data['titulo'] ?? ''}',
      detail: '${data['detalle'] ?? ''}',
      whatsapp: '${data['whatsapp'] ?? ''}',
      instagram: '${data['instagram'] ?? ''}',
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

  static Timestamp _expiry(int days) =>
      Timestamp.fromDate(DateTime.now().add(Duration(days: days)));

  /// [days] `null` o `0`: sin vencimiento.
  Future<void> create(Uint8List image, AdText text, {int? days}) async {
    final url = await _upload(image);
    await _ads.add({
      'imagenUrl': url,
      'titulo': text.title,
      'detalle': text.detail,
      'whatsapp': text.whatsapp,
      'instagram': text.instagram,
      'creadoPor': _uid(),
      'creadoEn': FieldValue.serverTimestamp(),
      'venceEn': days == null || days == 0 ? null : _expiry(days),
    });
  }

  /// [days] `null` deja el vencimiento como estaba; `0` lo quita.
  Future<void> update(
    Ad ad,
    AdText text, {
    int? days,
    Uint8List? newImage,
  }) async {
    final url = newImage == null ? ad.imageUrl : await _upload(newImage);
    await _ads.doc(ad.id).update({
      'imagenUrl': url,
      'titulo': text.title,
      'detalle': text.detail,
      'whatsapp': text.whatsapp,
      'instagram': text.instagram,
      if (days != null) 'venceEn': days == 0 ? null : _expiry(days),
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
