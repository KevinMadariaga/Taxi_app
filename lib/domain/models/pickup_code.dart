/// Código de 4 dígitos que el cliente ve en pantalla y le dicta al conductor
/// para empezar el viaje.
class PickupCode {
  const PickupCode({required this.code, this.validated = false});

  final String code;
  final bool validated;
}

enum PickupCodeResult {
  correct,
  incorrect,

  /// El viaje aún no tiene código.
  notGenerated,

  /// Ya hay una validación en vuelo: este intento se ignora.
  inProgress,
}
