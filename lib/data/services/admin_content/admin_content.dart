import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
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
