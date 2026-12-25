import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/notifications/support_alerts_service.dart';

void main() {
  test('004 RF-18: avisa por el envío de un conductor o de un cliente', () {
    const envio = {'id': 'e1'};
    expect(SupportAlertsService.avisaIdentidad({'envio': envio}), isTrue);
    expect(
      SupportAlertsService.avisaIdentidad({
        'envio': envio,
        'rolCuenta': 'conductor',
      }),
      isTrue,
    );
    expect(
      SupportAlertsService.avisaIdentidad({
        'envio': envio,
        'rolCuenta': 'cliente',
      }),
      isTrue,
    );
    expect(SupportAlertsService.avisaIdentidad({'envio': null}), isFalse);
    expect(SupportAlertsService.avisaIdentidad(null), isFalse);
  });
}
