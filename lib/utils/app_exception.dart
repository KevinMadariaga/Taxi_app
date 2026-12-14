/// Error con un mensaje en español listo para mostrar al usuario.
///
/// Los services traducen las excepciones técnicas (plugins, Firebase, red) a
/// este tipo: el `toString()` crudo de una excepción nunca llega a la UI.
class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Sin conexión a internet.
///
/// Tipo propio porque cambia decisiones: al abrir la app sin red NO se manda
/// al usuario a "completar perfil" solo por no poder confirmarlo.
class NoConnectionException extends AppException {
  const NoConnectionException()
    : super(
        'No tienes conexión a internet. Verifica tu conexión e intenta de nuevo.',
      );
}
