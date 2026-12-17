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

  bool isActive(DateTime now) => expiresAt == null || expiresAt!.isAfter(now);

  /// Tocarlo abre el detalle: hay algo más que la imagen.
  bool get hasDetail =>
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
});
