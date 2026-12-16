import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// Sube la foto de perfil a Firebase Storage, comprimida a WebP de ≤100 KB.
class ProfileImageStorageService {
  ProfileImageStorageService({FirebaseStorage? storage})
    : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  static const int _maxBytes = 100 * 1024;
  static const List<int> _qualities = <int>[80, 75, 70];
  static const List<int> _sizes = <int>[512, 480, 440, 400, 360, 320];

  /// Devuelve la URL de descarga. La ruta (`usuarios/{uid}/profile_*.webp`)
  /// no cambia: la validan las reglas de Storage.
  Future<String> upload({required String uid, required File file}) async {
    final optimized = await _compressToWebP(file);

    final ref = _storage.ref().child(
      'usuarios/$uid/profile_${DateTime.now().millisecondsSinceEpoch}.webp',
    );

    final task = await ref.putData(
      optimized,
      SettableMetadata(contentType: 'image/webp'),
    );

    return task.ref.getDownloadURL();
  }

  /// Sube una foto ya recortada y comprimida. [kind]: `profile` o `vehicle`.
  ///
  /// El tipo va explícito: las reglas de Storage exigen `image/*`.
  Future<String> uploadReady({
    required String uid,
    required File file,
    required String kind,
  }) async {
    final ref = _storage.ref().child(
      'usuarios/$uid/${kind}_${DateTime.now().millisecondsSinceEpoch}.webp',
    );
    final task = await ref.putFile(
      file,
      SettableMetadata(contentType: 'image/webp'),
    );
    return task.ref.getDownloadURL();
  }

  /// Comprobante de pago: solo lo leen quien lo sube y los administradores.
  /// Comprimido sin recortar, que se lea el valor y la fecha.
  Future<String> uploadReceipt({
    required String uid,
    required File file,
  }) async {
    final bytes = await FlutterImageCompress.compressWithList(
      await file.readAsBytes(),
      format: CompressFormat.webp,
      quality: 80,
      minWidth: 1080,
      minHeight: 1080,
    );
    final ref = _storage.ref().child(
      'comprobantes/$uid/pago_${DateTime.now().millisecondsSinceEpoch}.webp',
    );
    final task = await ref.putData(
      bytes,
      SettableMetadata(contentType: 'image/webp'),
    );
    return task.ref.getDownloadURL();
  }

  Future<void> deleteByUrl(String url) => _storage.refFromURL(url).delete();

  /// Prueba calidades y tamaños de mayor a menor hasta quedar bajo el límite.
  Future<Uint8List> _compressToWebP(File file) async {
    final source = await file.readAsBytes();

    Uint8List? best;
    for (final quality in _qualities) {
      for (final size in _sizes) {
        final compressed = await FlutterImageCompress.compressWithList(
          source,
          format: CompressFormat.webp,
          quality: quality,
          minWidth: size,
          minHeight: size,
          keepExif: false,
        );
        if (compressed.isEmpty) continue;

        final candidate = Uint8List.fromList(compressed);
        if (best == null || candidate.length < best.length) best = candidate;
        if (candidate.length <= _maxBytes) return candidate;
      }
    }

    throw const AppException(
      'La imagen supera 100 KB después de optimizarla. Intenta con otra foto.',
    );
  }
}
