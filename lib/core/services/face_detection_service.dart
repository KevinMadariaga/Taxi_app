import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';

/// Valida que una foto de perfil contenga un rostro humano real y
/// razonablemente enmarcado, para evitar que clientes/conductores suban
/// cualquier imagen (paisajes, capturas, fotos de terceros a distancia) en
/// vez de una foto propia — protección básica de identidad visible para el
/// otro lado del viaje.
///
/// Corre 100% on-device (ML Kit), sin llamadas a red ni costo de backend.
class FaceDetectionService {
  FaceDetectionService()
    : _detector = FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.accurate,
          minFaceSize: 0.2, // el rostro debe ocupar al menos ~20% del cuadro
        ),
      );

  final FaceDetector _detector;

  /// true si `imagePath` contiene al menos un rostro razonablemente grande.
  /// En caso de error de procesamiento (formato raro, fallo del modelo),
  /// devuelve `true` para no bloquear al usuario por un falso negativo del
  /// detector — la validación es una protección adicional, no la única capa.
  Future<bool> hasFace(String imagePath) async {
    try {
      final file = File(imagePath);
      if (!await file.exists()) return false;
      return (await _detect(imagePath)).isNotEmpty;
    } catch (_) {
      return true;
    }
  }

  /// Cuántos rostros razonablemente grandes hay en `imagePath`; `null` si el
  /// detector falla, para que quien llama decida (validar la identidad lo
  /// deja pasar: el administrador compara las fotos igual).
  Future<int?> countFaces(String imagePath) async {
    try {
      return (await _detect(imagePath)).length;
    } catch (_) {
      return null;
    }
  }

  /// En iPhone, ML Kit no encuentra la cara en la foto tal como sale de la
  /// cámara y sí en una copia re-guardada más pequeña.
  Future<List<Face>> _detect(String path) async {
    final copy = Platform.isIOS
        ? await FlutterImageCompress.compressAndGetFile(
            path,
            '$path.face.jpg',
            minWidth: 720,
            minHeight: 960,
            quality: 90,
          )
        : null;
    try {
      return await _detector.processImage(
        InputImage.fromFilePath(copy?.path ?? path),
      );
    } finally {
      if (copy != null) File(copy.path).delete().ignore();
    }
  }

  Future<void> dispose() async {
    try {
      await _detector.close();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'face_detection_service');
    }
  }
}
