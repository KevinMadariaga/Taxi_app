import 'package:taxi_app/domain/models/coordinates.dart';

/// Abrir otras apps del teléfono.
abstract class ExternalAppsRepository {
  /// Abre un chat de WhatsApp con [message] escrito. `false` si no se pudo.
  Future<bool> openWhatsApp({required String phone, required String message});

  /// Abre [link] en su app (WhatsApp, Instagram, navegador). `false` si no
  /// se pudo.
  Future<bool> openLink(Uri link);

  /// Abre el marcador con [number]. `false` si no se pudo.
  Future<bool> dial(String number);

  /// Abre Google Maps con la ruta hasta [destination]. `false` si no se pudo.
  Future<bool> openNavigation(Coordinates destination);
}
