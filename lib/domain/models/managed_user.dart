import 'account_profile.dart';

/// Usuario visto por el administrador: su perfil y en qué va su registro.
class ManagedUser {
  const ManagedUser({
    required this.profile,
    this.isDriver = false,
    this.isRegistrationComplete = false,
    this.registeredAt,
    this.activationRequested = false,
    this.activationRequestedAt,
    this.isDisabled = false,
  });

  final AccountProfile profile;

  /// Conductor, o pidió serlo.
  final bool isDriver;

  /// Los clientes que no lo terminaron solo se cuentan.
  final bool isRegistrationComplete;
  final DateTime? registeredAt;

  /// Pidió ser conductor (`solicitudConductor`) y cuándo.
  final bool activationRequested;
  final DateTime? activationRequestedAt;
  final bool isDisabled;

  String get id => profile.driver.id;

  ManagedUser copyWith({bool? isDisabled}) => ManagedUser(
    profile: profile,
    isDriver: isDriver,
    isRegistrationComplete: isRegistrationComplete,
    registeredAt: registeredAt,
    activationRequested: activationRequested,
    activationRequestedAt: activationRequestedAt,
    isDisabled: isDisabled ?? this.isDisabled,
  );

  String get name {
    final name = '${profile.firstName} ${profile.lastName}'.trim();
    return name.isNotEmpty ? name : (isDriver ? 'Conductor' : 'Cliente');
  }

  /// "ABC123 · Spark Rojo", con lo que haya.
  String get vehicleText {
    final driver = profile.driver;
    return [
      (driver.plate ?? '').toUpperCase(),
      '${driver.vehicleModel} ${driver.vehicleColor}'.trim(),
    ].where((part) => part.isNotEmpty).join(' · ');
  }

  static const newFor = Duration(days: 7);

  bool isNewAt(DateTime now) {
    final since = registeredAt;
    return since != null && now.difference(since) <= newFor;
  }

  /// Por nombre (en cualquier parte, sin acentos), teléfono o placa.
  bool matches(String query) {
    final text = _plain(query);
    if (text.isEmpty) return true;
    if (_plain('${profile.firstName} ${profile.lastName}').contains(text)) {
      return true;
    }
    final digits = text.replaceAll(RegExp('[^0-9]'), '');
    if (digits.isNotEmpty &&
        profile.phone.replaceAll(RegExp('[^0-9]'), '').contains(digits)) {
      return true;
    }
    final plate = text.replaceAll(RegExp('[^a-z0-9]'), '');
    return plate.isNotEmpty &&
        (profile.driver.plate ?? '')
            .toLowerCase()
            .replaceAll(RegExp('[^a-z0-9]'), '')
            .contains(plate);
  }

  static String _plain(String text) {
    const accented = 'áéíóúüñ';
    const plain = 'aeiouun';
    var out = text.toLowerCase().trim();
    for (var i = 0; i < accented.length; i++) {
      out = out.replaceAll(accented[i], plain[i]);
    }
    return out;
  }
}

/// De la más reciente a la más vieja; sin fecha, al final.
int newestFirst(DateTime? a, DateTime? b) {
  if (a == null || b == null) return (a == null ? 1 : 0) - (b == null ? 1 : 0);
  return b.compareTo(a);
}
