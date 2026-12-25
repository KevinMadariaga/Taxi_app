import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/services/optimizador_imagen.dart';

/// Foto lista para subir y su tipo.
typedef ReadyPhoto = ({Uint8List bytes, String contentType});

/// [bytes] (JPEG de la cámara) en WebP de unos [maxBytes], con el lado corto
/// de a lo sumo [shortSide]. Si no se puede convertir o no pesa menos, la
/// original: vale más enviarla que perder el envío.
Future<ReadyPhoto> compressPhoto(
  Uint8List bytes, {
  required int shortSide,
  required int maxBytes,
  @visibleForTesting Future<Uint8List> Function(Uint8List)? toWebP,
}) async {
  try {
    final webp = toWebP != null
        ? await toWebP(bytes)
        : await optimizarAWebP(
            bytes,
            // Un cuadrado: sirve igual para fotos verticales y horizontales.
            proporcion: 1,
            anchos: [shortSide],
            maxBytes: maxBytes,
            calidades: const [80, 70, 60],
          );
    if (webp.length < bytes.length) {
      return (bytes: webp, contentType: 'image/webp');
    }
  } catch (e) {
    debugPrint('No se pudo comprimir la foto: $e');
  }
  return (bytes: bytes, contentType: 'image/jpeg');
}

/// Comprime y sube a [path]. El nombre sigue en `.jpg` aunque sea WebP: lo
/// exigen `storage.rules` y las funciones; el formato lo dice `contentType`.
Future<void> uploadPhoto(
  String path,
  Uint8List bytes, {
  required int shortSide,
  required int maxBytes,
}) async {
  final photo = await compressPhoto(
    bytes,
    shortSide: shortSide,
    maxBytes: maxBytes,
  );
  await FirebaseStorage.instance
      .ref(path)
      .putData(photo.bytes, SettableMetadata(contentType: photo.contentType));
}
