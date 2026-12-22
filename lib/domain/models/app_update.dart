/// Resultado de buscar una versión nueva de la app.
class AppUpdate {
  const AppUpdate({
    required this.installedVersion,
    required this.hasUpdate,
    required this.isMandatory,
    this.storeVersion,
    this.minimumRequiredVersion,
    this.storeUrl,
    this.errorMessage,
    String? title,
    String? message,
  }) : _title = title,
       _message = message;

  static const defaultTitle = 'Hay una nueva versión de Ride';
  static const defaultMessage =
      'Actualiza Ride para seguir usándola con las últimas mejoras.';

  final String installedVersion;

  /// La de la tienda o, si no respondió, `latest_version`.
  final String? storeVersion;
  final String? minimumRequiredVersion;
  final String? storeUrl;
  final bool hasUpdate;

  /// La versión instalada ya no puede usarse.
  final bool isMandatory;

  /// La revisión no fue completa (la tienda no respondió o falló todo). Lo
  /// demás vale igual: una obligatoria sale con o sin tienda.
  final String? errorMessage;

  /// `update_title` y `update_message` de Remote Config, tal como llegan.
  final String? _title;
  final String? _message;

  bool get canSkip => hasUpdate && !isMandatory;

  String get title => _orDefault(_title, defaultTitle);
  String get message => _orDefault(_message, defaultMessage);

  /// "Versión 1.0.14 · Tu versión 1.0.13", o solo la instalada.
  String get versionLine {
    final store = storeVersion?.trim() ?? '';
    final mine = 'Tu versión $installedVersion';
    return store.isEmpty ? mine : 'Versión $store · $mine';
  }

  static String _orDefault(String? value, String fallback) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? fallback : text;
  }
}
