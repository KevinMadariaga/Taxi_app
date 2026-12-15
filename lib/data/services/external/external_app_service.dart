import 'package:url_launcher/url_launcher.dart';

/// Abre enlaces en otra app (WhatsApp, navegador).
class ExternalAppService {
  /// `false` si no hay app que lo abra.
  Future<bool> open(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  Future<bool> canOpen(Uri uri) => canLaunchUrl(uri);
}
