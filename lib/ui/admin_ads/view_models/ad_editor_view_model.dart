import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/services/image_cropper_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/ads/ads_repository.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/contact_links.dart';
import 'package:taxi_app/utils/result.dart';

// ponytail: elegir y recortar la foto siguen en core/services, como en la
// foto de perfil; se migran con la feature "fotos".

/// Crear o editar un anuncio del carrusel.
class AdEditorViewModel extends ChangeNotifier {
  AdEditorViewModel({
    required AdsRepository ads,
    this.editing,
    Future<String?> Function()? pickImage,
    Future<Uint8List?> Function(String path)? crop,
  }) : _ads = ads,
       _pick = pickImage ?? _pickFromGallery,
       _crop = crop ?? _cropAd {
    _reset();
    save = Command1<void, AdText>(_save)..addListener(notifyListeners);
  }

  /// Duración: `null` mantiene la que tenía (solo al editar), [noExpiry] o
  /// días.
  static const noExpiry = 0;
  static const dayOptions = [1, 3, 7, 15, 30];

  final AdsRepository _ads;

  /// `null` = uno nuevo.
  final Ad? editing;
  final Future<String?> Function() _pick;
  final Future<Uint8List?> Function(String path) _crop;

  late final Command1<void, AdText> save;

  bool get isEditing => editing != null;

  /// La foto elegida sin recortar: permite volver a recortarla.
  String? _original;
  bool get canRecrop => _original != null;

  Uint8List? _cropped;
  Uint8List? get croppedImage => _cropped;

  /// La que ya tenía el anuncio ('' = ninguna).
  late String currentImageUrl;

  int? _days;
  int? get days => _days;

  /// Lo que impidió guardar.
  String? get error => switch (save.result) {
    Error(:final error) => error is AppException ? error.message : '$error',
    _ => null,
  };

  void _reset() {
    final ad = editing;
    _original = null;
    _cropped = null;
    currentImageUrl = ad?.imageUrl ?? '';
    _days = ad == null ? noExpiry : null;
    _place = ad?.place;
    _audience = ad?.audience ?? PromotionAudience.clients;
    _testers = ad != null && ad.isTest ? ad.testers : null;
  }

  /// Deja el formulario listo para el siguiente (pestaña "Crear").
  void clear() {
    _reset();
    save.clearResult();
    notifyListeners();
  }

  /// `null`: para todos. Si no, es una prueba para estos usuarios.
  List<String>? _testers;
  List<String>? get testers => _testers;

  void setTesters(List<String>? value) {
    _testers = value;
    notifyListeners();
  }

  AdPlace? _place;
  AdPlace? get place => _place;

  void setPlace(AdPlace? value) {
    _place = value;
    notifyListeners();
  }

  late PromotionAudience _audience;
  PromotionAudience get audience => _audience;

  void setAudience(PromotionAudience value) {
    _audience = value;
    notifyListeners();
  }

  void setDays(int? value) {
    _days = value;
    notifyListeners();
  }

  /// `false` si no se pudo abrir el recorte.
  Future<bool> pickImage() async {
    final path = await _pick();
    if (path == null) return true;
    _original = path;
    return recrop();
  }

  Future<bool> recrop() async {
    final original = _original;
    if (original == null) return true;
    try {
      final cropped = await _crop(original);
      if (cropped != null) {
        _cropped = cropped;
        notifyListeners();
      }
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'editor de anuncio: recortar');
      return false;
    }
  }

  static String? whatsAppError(String value) {
    final v = value.trim();
    return v.isEmpty || whatsAppLink(v) != null
        ? null
        : 'Número no válido (ej. 300 123 4567).';
  }

  static String? instagramError(String value) {
    final v = value.trim();
    return v.isEmpty || instagramLink(v) != null
        ? null
        : 'Usuario no válido (ej. @minegocio).';
  }

  Future<Result<void>> _save(AdText text) async {
    final ad = editing;
    final image = _cropped;
    if (ad == null && image == null) {
      return _fail('Elige la imagen del anuncio.');
    }
    if (whatsAppError(text.whatsapp) != null ||
        instagramError(text.instagram) != null) {
      return _fail('Revisa el WhatsApp o el Instagram.');
    }
    final testers = _testers;
    if (testers != null && testers.isEmpty) {
      return _fail('Elige al menos un usuario de prueba.');
    }
    // Si no, saldría ya vencido y nadie lo vería.
    if (testers == null &&
        _days == null &&
        ad != null &&
        ad.isTest &&
        !ad.isActive(DateTime.now())) {
      return _fail('La prueba ya venció: elige cuánto tiempo se muestra.');
    }
    final trimmed = (
      title: text.title.trim(),
      detail: text.detail.trim(),
      whatsapp: text.whatsapp.trim(),
      instagram: text.instagram.trim(),
      place: _place,
    );
    if (ad == null) {
      return _ads.create(
        image!,
        trimmed,
        days: _days,
        testers: testers ?? const [],
        audience: _audience,
      );
    }
    return _ads.update(
      ad,
      trimmed,
      days: _days,
      newImage: image,
      testers: testers ?? const [],
      audience: _audience,
    );
  }

  Result<void> _fail(String message) => Result.error(AppException(message));

  @override
  void dispose() {
    save.removeListener(notifyListeners);
    super.dispose();
  }
}

Future<String?> _pickFromGallery() async => (await ImagePicker().pickImage(
  source: ImageSource.gallery,
  maxWidth: 2400,
  maxHeight: 2400,
  imageQuality: 95,
))?.path;

/// La misma pantalla de recorte que la foto de perfil, en 3:2.
Future<Uint8List?> _cropAd(String path) async =>
    (await const ImageCropperService().cropAnuncioImage(
      sourcePath: path,
    ))?.readAsBytes();
