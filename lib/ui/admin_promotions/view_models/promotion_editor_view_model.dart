import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/services/image_cropper_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

// ponytail: elegir y recortar la foto siguen en core/services, como en la
// foto de perfil; se migran con la feature "fotos".

/// Enviar una promoción o corregir una ya enviada (no vuelve a notificar).
class PromotionEditorViewModel extends ChangeNotifier {
  PromotionEditorViewModel({
    required PromotionsRepository promotions,
    this.editing,
  }) : _promotions = promotions {
    _reset();
    save = Command1<void, ({String title, String body})>(_save)
      ..addListener(notifyListeners);
  }

  static const dayOptions = [1, 3, 7, 15, 30];

  final PromotionsRepository _promotions;

  /// `null` = una nueva.
  final Promotion? editing;

  late final Command1<void, ({String title, String body})> save;

  bool get isEditing => editing != null;

  Uint8List? _image;
  Uint8List? get image => _image;

  /// La que ya tenía ('' = ninguna).
  late String currentImageUrl;

  late PromotionAudience _audience;
  PromotionAudience get audience => _audience;

  /// `null` solo al editar: deja la vigencia como estaba.
  int? _days;
  int? get days => _days;

  /// Lo que impidió enviar.
  String? get error => switch (save.result) {
    Error(:final error) => error is AppException ? error.message : '$error',
    _ => null,
  };

  void _reset() {
    final p = editing;
    _image = null;
    currentImageUrl = p?.imageUrl ?? '';
    _audience = p?.audience ?? PromotionAudience.everyone;
    _days = p == null ? 3 : null;
    _testers = p != null && p.isTest ? p.testers : null;
  }

  /// Lista para la siguiente (pestaña "Crear").
  void clear() {
    _reset();
    save.clearResult();
    notifyListeners();
  }

  void setAudience(PromotionAudience value) {
    _audience = value;
    notifyListeners();
  }

  /// `null`: para el público elegido. Si no, es una prueba para estos.
  List<String>? _testers;
  List<String>? get testers => _testers;

  void setTesters(List<String>? value) {
    _testers = value;
    // Al enviarla a todos no hay vigencia anterior que mantener.
    if (publishesTest) _days ??= 3;
    notifyListeners();
  }

  /// Guardar una prueba sin usuarios de prueba: se envía de verdad.
  bool get publishesTest => (editing?.isTest ?? false) && _testers == null;

  void setDays(int? value) {
    _days = value;
    notifyListeners();
  }

  void removeImage() {
    _image = null;
    currentImageUrl = '';
    notifyListeners();
  }

  /// `false` si no se pudo abrir el recorte.
  Future<bool> pickImage() async {
    try {
      final bytes = await _pickAndCrop();
      if (bytes != null) {
        _image = bytes;
        notifyListeners();
      }
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'editor de promoción: recortar');
      return false;
    }
  }

  Future<Result<void>> _save(({String title, String body}) text) async {
    final title = text.title.trim();
    final body = text.body.trim();
    if (title.isEmpty || body.isEmpty) {
      return const Result.error(
        AppException('Escribe el título y el mensaje.'),
      );
    }
    final testers = _testers;
    if (testers != null && testers.isEmpty) {
      return const Result.error(
        AppException('Elige al menos un usuario de prueba.'),
      );
    }
    final promo = editing;
    if (promo != null && publishesTest) {
      final sent = await _promotions.send(
        title: title,
        body: body,
        audience: _audience,
        days: _days ?? 3,
        image: _image,
        imageUrl: currentImageUrl,
      );
      if (sent is! Ok) return sent;
      // Ya llegó a todos: si quitar la prueba falla, no se ofrece reenviar.
      // Con otra imagen (o sin ella), la anterior se borra con la prueba.
      if (_image == null && currentImageUrl.isNotEmpty) {
        await _promotions.deleteTest(promo);
      } else {
        await _promotions.delete(promo);
      }
      return sent;
    }
    if (promo != null) {
      return _promotions.update(
        promo,
        title: title,
        body: body,
        audience: _audience,
        days: _days,
        newImage: _image,
        removeImage: _image == null && currentImageUrl.isEmpty,
        testers: testers ?? const [],
      );
    }
    return _promotions.send(
      title: title,
      body: body,
      audience: _audience,
      days: _days ?? 3,
      image: _image,
      testers: testers ?? const [],
    );
  }

  @override
  void dispose() {
    save.removeListener(notifyListeners);
    super.dispose();
  }
}

/// La misma pantalla de recorte que la foto de perfil: cuadrada con guía
/// circular, como se ve en la ventana.
Future<Uint8List?> _pickAndCrop() async {
  final photo = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 2400,
    maxHeight: 2400,
    imageQuality: 95,
  );
  if (photo == null) return null;
  final file = await const ImageCropperService().cropPromocionImage(
    sourcePath: photo.path,
  );
  return file?.readAsBytes();
}
