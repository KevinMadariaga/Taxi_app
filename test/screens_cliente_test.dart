import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/screens/usuario_cliente/presentacion/view/historial_viaje_cliente.dart';
import 'test_helpers/firebase_test_setup.dart';

void main() {
  setUpAll(() async {
    await setupFirebaseForTests();
  });
  group('Vistas cliente', () {
    testWidgets('HistorialCliente se puede construir', (tester) async {
      await tester.pumpWidget(MaterialApp(home: HistorialCliente()));
      expect(find.byType(HistorialCliente), findsOneWidget);
    });
  });
}
