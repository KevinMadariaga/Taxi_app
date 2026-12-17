import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/utils/contact_links.dart';

void main() {
  test('WhatsApp: celular colombiano recibe el 57; con indicativo queda', () {
    expect(
      whatsAppLink('300 123-4567').toString(),
      'https://wa.me/573001234567',
    );
    expect(
      whatsAppLink('+57 300 1234567', message: 'Hola').toString(),
      'https://wa.me/573001234567?text=Hola',
    );
    expect(whatsAppLink('123'), isNull);
  });

  test('Instagram: @usuario, usuario o enlace', () {
    const expected = 'https://www.instagram.com/mi.negocio_1/';
    expect(instagramLink('@mi.negocio_1').toString(), expected);
    expect(instagramLink('mi.negocio_1').toString(), expected);
    expect(
      instagramLink('https://instagram.com/mi.negocio_1?igsh=x').toString(),
      expected,
    );
    expect(instagramLink('no válido!'), isNull);
  });
}
