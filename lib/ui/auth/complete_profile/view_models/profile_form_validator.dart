import 'package:taxi_app/core/validators/name_validator.dart';

/// Campos obligatorios de "Completa tu perfil", en el orden en que aparecen
/// en pantalla (el primero con error es al que se lleva el foco).
enum ProfileField { photo, firstName, lastName, phone }

/// Valores del formulario en un instante dado.
class ProfileForm {
  const ProfileForm({
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.hasPhoto,
  });

  final String firstName;
  final String lastName;
  final String phone;
  final bool hasPhoto;
}

class FieldError {
  const FieldError(this.message, {required this.missing});

  final String message;

  /// `true` si falta el dato; `false` si está pero con formato inválido.
  final bool missing;
}

/// Deja solo los últimos 10 dígitos (quita `+57`, espacios, guiones).
String normalizePhone10(String? input) {
  final digits = (input ?? '').replaceAll(RegExp(r'\D'), '');
  return digits.length <= 10 ? digits : digits.substring(digits.length - 10);
}

/// Errores por campo; vacío si el formulario se puede enviar.
Map<ProfileField, FieldError> validateClientProfile(ProfileForm f) {
  final errors = <ProfileField, FieldError>{};

  if (!f.hasPhoto) {
    errors[ProfileField.photo] = const FieldError(
      'Agrega tu foto de perfil.',
      missing: true,
    );
  }

  final firstName = _validateName(f.firstName, 'nombre');
  if (firstName != null) errors[ProfileField.firstName] = firstName;

  final lastName = _validateName(f.lastName, 'apellido');
  if (lastName != null) errors[ProfileField.lastName] = lastName;

  final phone = normalizePhone10(f.phone);
  if (phone.isEmpty) {
    errors[ProfileField.phone] = const FieldError(
      'Escribe tu número de celular.',
      missing: true,
    );
  } else if (phone.length != 10) {
    final left = 10 - phone.length;
    errors[ProfileField.phone] = FieldError(
      'El celular debe tener 10 dígitos (te '
      '${left == 1 ? 'falta 1' : 'faltan $left'}).',
      missing: false,
    );
  }

  return errors;
}

FieldError? _validateName(String value, String label) {
  final v = value.trim();
  if (v.isEmpty) return FieldError('Escribe tu $label.', missing: true);
  if (NameValidator.validateRequired(v, fieldName: label) != null) {
    return FieldError(
      'Tu $label solo puede tener letras y espacios.',
      missing: false,
    );
  }
  if (v.length < 2) {
    return FieldError('Tu $label es muy corto.', missing: false);
  }
  return null;
}

const Map<ProfileField, String> _fieldLabels = {
  ProfileField.photo: 'tu foto de perfil',
  ProfileField.firstName: 'tu nombre',
  ProfileField.lastName: 'tu apellido',
  ProfileField.phone: 'tu teléfono',
};

/// Resumen para el banner: "Falta completar tu nombre y tu foto de perfil
/// para poder registrarte." `null` si no hay errores.
String? profileSummaryMessage(Map<ProfileField, FieldError> errors) {
  if (errors.isEmpty) return null;
  String list(Iterable<ProfileField> fields) {
    final n = fields.map((c) => _fieldLabels[c]!).toList();
    return n.length == 1
        ? n.first
        : '${n.sublist(0, n.length - 1).join(', ')} y ${n.last}';
  }

  // Orden de pantalla, no el de inserción del mapa.
  final ordered = ProfileField.values.where(errors.containsKey);
  final missing = ordered.where((c) => errors[c]!.missing);
  final invalid = ordered.where((c) => !errors[c]!.missing);

  final parts = [
    if (missing.isNotEmpty) 'Falta completar ${list(missing)}',
    if (invalid.isNotEmpty)
      '${missing.isEmpty ? 'Revisa' : 'revisa'} ${list(invalid)}',
  ];
  return '${parts.join(' y ')} para poder registrarte.';
}
