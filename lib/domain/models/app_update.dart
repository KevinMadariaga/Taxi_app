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
  });

  final String installedVersion;
  final String? storeVersion;
  final String? minimumRequiredVersion;
  final String? storeUrl;
  final bool hasUpdate;

  /// La versión instalada ya no puede usarse.
  final bool isMandatory;
  final String? errorMessage;

  bool get canSkip => hasUpdate && !isMandatory;
}
