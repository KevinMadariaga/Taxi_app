import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:typed_data';

import 'package:taxi_app/core/services/image_upload_service.dart';
import 'package:taxi_app/core/services/optimizador_imagen.dart';

// Lo que comparten anuncios y promociones del panel.

/// Optimiza [image] a WebP y la sube a la carpeta del admin. La usan
/// anuncios y promociones.
Future<String> uploadAdminImage(
  ImageUploadService images,
  Uint8List image, {
  required String uid,
  required String prefix,
  required double aspectRatio,
  required List<int> widths,
  required int maxBytes,
}) async {
  final webp = await optimizarAWebP(
    image,
    proporcion: aspectRatio,
    anchos: widths,
    maxBytes: maxBytes,
  );
  return images.uploadBytes(
    bytes: webp,
    storagePath:
        'usuarios/$uid/${prefix}_${DateTime.now().millisecondsSinceEpoch}.webp',
  );
}

/// Qué decirle al admin cuando guardar, enviar o borrar falla: distingue un
/// permiso negado (reglas, rol) de un problema de red.
String adminActionError(Object error, {String action = 'guardar'}) {
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return 'No tienes permiso para $action esto. Verifica que tu cuenta '
            'sea de administrador.';
      case 'resource-exhausted':
        // El servidor ya explica el límite y cuándo reintentar.
        return error.message ?? 'Llegaste al límite. Inténtalo más tarde.';
      case 'not-found':
        return 'Ya no existe: puede que otro admin lo haya borrado.';
      case 'unavailable':
      case 'deadline-exceeded':
        break;
      default:
        return 'No se pudo $action (${error.code}). Inténtalo de nuevo.';
    }
  }
  return 'No se pudo $action. Revisa tu conexión e inténtalo de nuevo.';
}

/// Las versiones instaladas solo miran `venceEn`: para que no muestren algo
/// (una prueba, o un anuncio solo de conductores), se guarda ya vencido
/// (1970) y su vencimiento real va en `venceReal`. Con [editing] se borran los
/// campos que ya no aplican.
Map<String, Object?> testableExpiry(
  DateTime? expiresAt,
  List<String> testers, {
  bool hidden = false,
  bool editing = false,
}) {
  final hide = hidden || testers.isNotEmpty;
  final real = expiresAt == null ? null : Timestamp.fromDate(expiresAt);
  return {
    'venceEn': hide ? Timestamp.fromMillisecondsSinceEpoch(0) : real,
    if (hide)
      'venceReal': real
    else if (editing)
      'venceReal': FieldValue.delete(),
    if (testers.isNotEmpty)
      'pruebaPara': testers
    else if (editing)
      'pruebaPara': FieldValue.delete(),
  };
}

/// Lo contrario de [testableExpiry], para quien tiene la sesión [uid].
({DateTime? expiresAt, List<String> testers, bool forMe}) readExpiry(
  Map<String, dynamic> data,
  String? Function()? uid,
) {
  final list = data['pruebaPara'];
  final testers = list is List ? list.whereType<String>().toList() : <String>[];
  final expiry = data[data.containsKey('venceReal') ? 'venceReal' : 'venceEn'];
  return (
    expiresAt: (expiry as Timestamp?)?.toDate(),
    testers: testers,
    forMe: testers.isEmpty || testers.contains(uid?.call()),
  );
}
