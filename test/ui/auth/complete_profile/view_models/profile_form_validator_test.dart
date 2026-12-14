import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/auth/complete_profile/view_models/profile_form_validator.dart';

ProfileForm f({
  String firstName = 'Laura',
  String lastName = 'Gómez',
  String phone = '3001234567',
  bool hasPhoto = true,
}) => ProfileForm(
  firstName: firstName,
  lastName: lastName,
  phone: phone,
  hasPhoto: hasPhoto,
);

void main() {
  test('formulario completo no tiene errores', () {
    expect(validateClientProfile(f()), isEmpty);
    expect(profileSummaryMessage(validateClientProfile(f())), isNull);
  });

  test('todo vacío: lista lo que falta en orden de pantalla', () {
    final e = validateClientProfile(
      f(firstName: ' ', lastName: '', phone: '', hasPhoto: false),
    );
    expect(e.keys, containsAll(ProfileField.values));
    expect(
      profileSummaryMessage(e),
      'Falta completar tu foto de perfil, tu nombre, tu apellido y tu '
      'teléfono para poder registrarte.',
    );
  });

  test('falta un campo y otro es inválido', () {
    final e = validateClientProfile(f(firstName: '', phone: '300123'));
    expect(e[ProfileField.firstName]!.missing, isTrue);
    expect(e[ProfileField.phone]!.missing, isFalse);
    expect(e[ProfileField.phone]!.message, contains('faltan 4'));
    expect(
      profileSummaryMessage(e),
      'Falta completar tu nombre y revisa tu teléfono para poder registrarte.',
    );
  });

  test('solo inválidos empieza con "Revisa"', () {
    final e = validateClientProfile(f(lastName: 'G0mez'));
    expect(
      profileSummaryMessage(e),
      'Revisa tu apellido para poder registrarte.',
    );
  });

  test('nombre de una letra es muy corto; acentos y ñ son válidos', () {
    expect(
      validateClientProfile(f(firstName: 'A'))[ProfileField.firstName],
      isNotNull,
    );
    expect(validateClientProfile(f(firstName: 'Íñigo José')), isEmpty);
  });

  test('normaliza el teléfono a los últimos 10 dígitos', () {
    expect(normalizePhone10('+57 300-123-4567'), '3001234567');
    expect(validateClientProfile(f(phone: '+57 300 123 4567')), isEmpty);
  });
}
