import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/ui/client_home/widgets/advertise_business.dart';

void main() {
  test('el WhatsApp de Ride', () {
    expect(AppConstants.whatsappContacto, '573151770319');
  });

  test('el mensaje de publicidad pide lo necesario para cotizar', () {
    for (final parte in [
      'promocionar mi negocio',
      'Planes y precios',
      'Nombre:',
      'Tipo de negocio:',
    ]) {
      expect(advertisingWhatsAppMessage, contains(parte));
    }
    // Se manda por URL: tiene que sobrevivir a la codificación.
    final url = Uri.parse(
      'https://wa.me/${AppConstants.whatsappContacto}'
      '?text=${Uri.encodeComponent(advertisingWhatsAppMessage)}',
    );
    expect(url.queryParameters['text'], advertisingWhatsAppMessage);
  });
}
