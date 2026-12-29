/// Nombres de las rutas con nombre de la app.
///
/// Viven en `core` (y no en `routing/app_routes.dart`) para que los servicios
/// de `core` —p. ej. `PushService` al tocar una notificación— puedan navegar
/// sin importar pantallas: `routing/` depende de las pantallas, `core` no.
class RutasApp {
  RutasApp._();

  static const String splash = '/';
  static const String login = '/login';
  static const String adminHome = '/admin-home';

  /// Args: `initialTab` (int) — 0 Reportes, 1 Mensajes, 2 Sugerencias.
  static const String adminHub = '/admin-hub';

  /// Conductores por validar su identidad (spec 002).
  static const String adminIdentidad = '/admin/validar-identidad';

  static const String conductorInicio = '/conductor/inicio';

  /// Args: `authUid` (String?), `transicionInicio` (bool) — `true` usa
  /// `transicionInicioCliente` (entrada tras login) en vez de la de Material.
  static const String clienteInicio = '/cliente/inicio';

  /// Args: `solicitudId` (String), `initialClientLocation` (LatLng?).
  static const String buscandoTaxi = '/cliente/buscando-taxi';

  /// Args: `solicitudId` (String).
  static const String resumenCliente = '/cliente/resumen';

  /// Args: `solicitudId` (String).
  static const String resumenConductor = '/conductor/resumen';

  /// "Mis comisiones": saldo para comisiones de carreras y recargas.
  static const String saldoConductor = '/conductor/saldo';

  /// Lo que se abre encima de "Mis comisiones" (movimientos, detalle): solo lo
  /// marca, no se abre por nombre. El aviso de un abono lo cierra para volver
  /// a ella.
  static const String saldoConductorDetalle = '/conductor/saldo/detalle';

  /// "Validar identidad" del conductor (spec 002).
  static const String validarIdentidad = '/conductor/validar-identidad';

  /// Fotos de la tarjeta de propiedad del vehículo que ya tiene, enviadas
  /// solas (spec 004, RF-41). Args: `tipo` (`carro` o `moto`).
  static const String tarjetaPropiedad = '/conductor/tarjeta-propiedad';

  // Pantallas de la sección "Ayuda" del cliente.

  /// Chat de soporte (en vivo con el asesor). Argumento opcional
  /// `userType`; sin él, la pantalla lo resuelve del perfil.
  static const String soporteChat = '/soporte/chat';
}
