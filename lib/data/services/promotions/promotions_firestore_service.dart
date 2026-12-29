import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/core/services/image_upload_service.dart';
import 'package:taxi_app/data/services/admin_content/admin_content.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/domain/models/promotion.dart';

/// `promociones` en Firestore, el envío por la función `enviarPromocion`,
/// las ya vistas en este teléfono y la que el usuario pidió abrir tocando
/// su notificación.
class PromotionsFirestoreService {
  PromotionsFirestoreService({
    FirebaseFirestore? firestore,
    Future<void> Function(Map<String, Object?> data)? callSend,
    Future<Object?> Function(Map<String, Object?> data)? callMessage,
    String? Function()? currentUid,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _callSend = callSend,
       _callMessage = callMessage,
       _uid = currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid);

  final FirebaseFirestore _db;
  final Future<void> Function(Map<String, Object?>)? _callSend;
  final Future<Object?> Function(Map<String, Object?>)? _callMessage;
  final String? Function() _uid;

  // Perezoso: Storage se toca solo al subir o borrar una imagen.
  late final _images = ImageUploadService();
  PushService get _push => PushService.instance;

  CollectionReference<Map<String, dynamic>> get _promotions =>
      _db.collection('promociones');

  /// Más nueva primero: el historial del admin (50) o las recientes que
  /// puede mostrar el inicio (pocas).
  Stream<List<Promotion>> watch({int limit = 50}) => _promotions
      .orderBy('creadoEn', descending: true)
      .limit(limit)
      .snapshots()
      .map(
        (snap) => [for (final d in snap.docs) parse(d.id, d.data(), uid: _uid)],
      );

  /// `null` si ya no existe.
  Future<Promotion?> get(String id) async {
    final doc = await _promotions.doc(id).get();
    final data = doc.data();
    return data == null ? null : parse(doc.id, data, uid: _uid);
  }

  static Promotion parse(
    String id,
    Map<String, dynamic> data, {
    String? Function()? uid,
  }) {
    final expiry = readExpiry(data, uid);
    return Promotion(
      id: id,
      title: '${data['titulo'] ?? ''}',
      body: '${data['cuerpo'] ?? ''}',
      imageUrl: '${data['imagenUrl'] ?? ''}',
      audience: PromotionAudience.from(data['audiencia']),
      expiresAt: expiry.expiresAt,
      testers: expiry.testers,
      forMe: expiry.forMe,
      sentAt: (data['creadoEn'] as Timestamp?)?.toDate(),
    );
  }

  Future<String> _upload(Uint8List image) => uploadAdminImage(
    _images,
    image,
    uid: _uid() ?? '',
    prefix: 'promocion',
    aspectRatio: 1,
    widths: const [1080, 960, 860],
    maxBytes: 250 * 1024,
  );

  /// Sube la imagen (si hay) y la manda por la función, que la guarda y
  /// notifica.
  Future<void> send({
    required String title,
    required String body,
    required PromotionAudience audience,
    required int days,
    Uint8List? image,
    String imageUrl = '',
    List<String> testers = const [],
  }) async {
    final url = image == null ? imageUrl : await _upload(image);
    final data = <String, Object?>{
      'titulo': title,
      'cuerpo': body,
      'imagenUrl': url,
      'audiencia': audience.value,
      'diasVigencia': days,
      if (testers.isNotEmpty) 'pruebaPara': testers,
    };
    final call = _callSend;
    if (call != null) return call(data);
    await FirebaseFunctions.instance
        .httpsCallable(
          testers.isEmpty ? 'enviarPromocion' : 'enviarPromocionPrueba',
        )
        .call(data);
  }

  /// Solo notificación (`enviarMensaje`). [audience] `null`: a [userIds].
  Future<int?> sendMessage({
    required String title,
    required String body,
    required PromotionAudience? audience,
    required List<String> userIds,
  }) async {
    final data = <String, Object?>{
      'titulo': title,
      'cuerpo': body,
      'audiencia': audience?.value ?? 'usuarios',
      if (audience == null) 'uids': userIds,
    };
    final call = _callMessage;
    final answer = call != null
        ? await call(data)
        : (await FirebaseFunctions.instance
                  .httpsCallable('enviarMensaje')
                  .call<Object?>(data))
              .data;
    return answer is Map ? (answer['enviados'] as num?)?.toInt() : null;
  }

  /// Corrige una ya enviada (no vuelve a notificar). [newImage] reemplaza la
  /// actual, [removeImage] la quita y [days] `null` deja la vigencia.
  Future<void> update(
    Promotion promo, {
    required String title,
    required String body,
    required PromotionAudience audience,
    int? days,
    Uint8List? newImage,
    bool removeImage = false,
    List<String> testers = const [],
  }) async {
    var url = promo.imageUrl;
    if (newImage != null) {
      url = await _upload(newImage);
    } else if (removeImage) {
      url = '';
    }
    await _promotions.doc(promo.id).update({
      'titulo': title,
      'cuerpo': body,
      'audiencia': audience.value,
      'imagenUrl': url,
      // Sigue como estaba: prueba (con sus usuarios) o para todos.
      if (days != null || testers.isNotEmpty)
        ...testableExpiry(
          days == null
              ? promo.expiresAt
              : DateTime.now().add(Duration(days: days)),
          testers,
          editing: true,
        ),
      'editadoEn': FieldValue.serverTimestamp(),
    });
    // La imagen vieja ya no la usa nadie.
    if (url != promo.imageUrl) await _images.deleteByUrl(promo.imageUrl);
  }

  Future<void> delete(Promotion promo) async {
    await _promotions.doc(promo.id).delete();
    await _images.deleteByUrl(promo.imageUrl);
  }

  /// Quita la prueba ya enviada a todos; la imagen la sigue usando la nueva.
  Future<void> deleteTest(Promotion promo) =>
      _promotions.doc(promo.id).delete();

  static const _seenKey = 'promociones_vistas';

  Future<Set<String>> seenIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_seenKey) ?? const []).toSet();
  }

  Future<void> markSeen(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getStringList(_seenKey) ?? <String>[];
    if (seen.contains(id)) return;
    seen.add(id);
    // Solo importan las recientes: el inicio mira las últimas 5.
    await prefs.setStringList(
      _seenKey,
      seen.length > 30 ? seen.sublist(seen.length - 30) : seen,
    );
  }

  /// Cambia cuando el usuario toca una notificación o la campana.
  ValueListenable<String?> get requested => _push.promotionToOpen;

  /// La pedida, y la deja atendida. `forced`: desde la campana, se muestra
  /// aunque ya se haya visto.
  ({String id, bool forced})? takeRequest() {
    final id = _push.promotionToOpen.value;
    if (id == null) return null;
    _push.promotionToOpen.value = null;
    return (id: id, forced: _push.forcePromotion);
  }
}
