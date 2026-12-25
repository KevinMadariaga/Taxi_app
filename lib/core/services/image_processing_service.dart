import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:taxi_app/core/services/optimizador_imagen.dart';

/// Comprime a WebP las fotos de perfil y de vehículo ya recortadas, para que
/// ocupen lo menos posible en Storage sin verse mal en la app.
class ImageProcessingService {
  const ImageProcessingService();

  /// Una foto que ni comprimida baja de aquí no se sube.
  static const int rejectBytes = 1024 * 1024;

  /// Cuadrada, de 640 px o menos y unos 100 KB.
  Future<File> compressProfilePhoto(File file) =>
      _compress(file, shortSides: const [640, 512], maxBytes: 100 * 1024);

  /// Lado corto de 720 px o menos (960×720 en 4:3) y unos 150 KB.
  Future<File> compressVehiclePhoto(File file) =>
      _compress(file, shortSides: const [720, 600], maxBytes: 150 * 1024);

  /// Si no se puede comprimir, devuelve [file].
  Future<File> _compress(
    File file, {
    required List<int> shortSides,
    required int maxBytes,
  }) async {
    try {
      final webp = await optimizarAWebP(
        await file.readAsBytes(),
        // Un cuadrado: el lado corto manda, vertical u horizontal.
        proporcion: 1,
        anchos: shortSides,
        maxBytes: maxBytes,
        calidades: const [80, 70, 60],
      );
      final dir = await getTemporaryDirectory();
      final out = File(
        '${dir.path}/${DateTime.now().microsecondsSinceEpoch}_comp.webp',
      );
      return await out.writeAsBytes(webp);
    } catch (_) {
      return file;
    }
  }
}
