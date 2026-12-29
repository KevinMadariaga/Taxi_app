import 'coordinates.dart';
import 'promotion.dart';

/// Proporción de la imagen de un anuncio (ancho / alto): la de la tarjeta
/// del carrusel en un teléfono. El recorte, la vista previa y el detalle
/// usan la misma.
const double adAspectRatio = 3 / 2;

/// Anuncio de un negocio en el carrusel del inicio del cliente
/// (`anuncios/{id}`).
class Ad {
  const Ad({
    required this.id,
    required this.imageUrl,
    required this.createdAt,
    this.expiresAt,
    this.title = '',
    this.detail = '',
    this.whatsapp = '',
    this.instagram = '',
    this.place,
    this.testers = const [],
    this.forMe = true,
    this.audience = PromotionAudience.clients,
  });

  final String id;
  final String imageUrl;
  final DateTime createdAt;

  /// `null`: se muestra hasta que el admin lo borre.
  final DateTime? expiresAt;

  final String title;
  final String detail;

  /// Número del negocio, como lo escribió el admin.
  final String whatsapp;

  /// Usuario (`@negocio`) o enlace de Instagram.
  final String instagram;

  /// Dónde queda el negocio; `null` si no se marcó.
  final AdPlace? place;

  /// Vacío: es para todos. Con usuarios, es una prueba que solo ven ellos.
  final List<String> testers;

  /// `false`: es una prueba y este usuario no está en ella.
  final bool forMe;

  bool get isTest => testers.isNotEmpty;

  /// En qué inicio sale.
  final PromotionAudience audience;

  bool isFor(PromotionAudience who) =>
      audience == PromotionAudience.everyone || audience == who;

  bool isActive(DateTime now) => expiresAt == null || expiresAt!.isAfter(now);

  /// Tocarlo abre el detalle: hay algo más que la imagen.
  bool get hasDetail =>
      place != null ||
      title.isNotEmpty ||
      detail.isNotEmpty ||
      whatsapp.isNotEmpty ||
      instagram.isNotEmpty;
}

/// Lo que el admin escribe de un anuncio.
typedef AdText = ({
  String title,
  String detail,
  String whatsapp,
  String instagram,
  AdPlace? place,
});

typedef AdPlace = ({Coordinates position, String address});
