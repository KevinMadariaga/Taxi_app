import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/entidades/codigo_verificacion_entity.dart';
import 'package:taxi_app/caracteristicas/viaje_cliente/dominio/casos_uso/cancelar_viaje_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_cliente/dominio/casos_uso/confirmar_voy_en_camino_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_cliente/presentacion/viewmodels/viaje_cliente_viewmodel.dart';
import 'package:taxi_app/caracteristicas/viaje_cliente/presentacion/widgets/trip_info_card/trip_info_card.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/datos/fuentes/ruta_datasource.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/casos_uso/actualizar_estado_viaje_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/casos_uso/watch_viaje_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/entidades/participante_viaje_entity.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/entidades/viaje_entity.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/repositorios/viaje_repository.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/presentacion/controladores/chat_controller.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';

import 'test_helpers/firebase_test_setup.dart';

/// La hoja del cliente mide lo que su contenido: en cualquier pantalla cabe sin
/// deslizar y el mapa conserva espacio entre ella y la tarjeta del tiempo.
class _FakeViajeRepository implements ViajeRepository {
  @override
  Stream<ViajeEntity> watchViaje(String viajeId) => const Stream.empty();

  @override
  Future<void> actualizarEstado({
    required String viajeId,
    required String estado,
    Map<String, dynamic>? extra,
  }) async {}

  @override
  Future<void> cancelar({
    required String viajeId,
    required String canceladoPor,
    String? motivo,
  }) async {}

  @override
  Future<void> actualizarInfoConductor({
    required String viajeId,
    required Map<String, dynamic> datosConductor,
  }) async {}
}

const _conductor = ParticipanteViajeEntity(
  id: 'c1',
  nombre: 'Juan Carlos Rodríguez',
  fotoUrl: '',
  fotoVehiculoUrl: '',
  placaVehiculo: 'ABC123',
  calificacion: 4.87,
  totalCalificaciones: 42,
  direccion: 'Calle 1',
  ubicacion: LatLng(4.60, -74.08),
);

const _cliente = ParticipanteViajeEntity(
  id: 'u1',
  nombre: 'Ana',
  fotoUrl: '',
  fotoVehiculoUrl: '',
  placaVehiculo: '',
  calificacion: 5,
  totalCalificaciones: 3,
  direccion: 'Calle 2',
  ubicacion: LatLng(4.61, -74.07),
);

ViajeClienteViewModel _buildVm([String estado = SolicitudEstado.asignado]) {
  final repo = _FakeViajeRepository();
  final vm = ViajeClienteViewModel(
    viajeId: 'v1',
    clienteId: 'u1',
    watchViaje: WatchViajeUseCase(repo),
    confirmarVoyEnCamino: ConfirmarVoyEnCaminoUseCase(
      ActualizarEstadoViajeUseCase(repo),
    ),
    cancelarViaje: CancelarViajeUseCase(repo),
    rutaDatasource: RutaDatasource(),
    chatController: ChatController(
      viajeId: 'v1',
      currentUserId: 'u1',
      otherPartyLabel: 'conductor',
    ),
  );
  vm.viaje = ViajeEntity(
    id: 'v1',
    estado: estado,
    cliente: _cliente,
    conductor: _conductor,
    destino: const DestinoViajeEntity(
      direccion: 'Cl. 7 # 29-14',
      ubicacion: LatLng(4.65, -74.05),
    ),
    updatedAt: DateTime(2026, 1, 1),
  );
  return vm;
}

final _codigo = CodigoVerificacionEntity(
  codigo: '4827',
  generadoEn: DateTime(2026, 1, 1),
  validadoEn: null,
);

/// Muestra la pantalla y devuelve lo que tapan la tarjeta y la hoja.
Future<EdgeInsets> _mostrar(
  WidgetTester tester, {
  Size pantalla = const Size(390, 844),
  String estado = SolicitudEstado.asignado,
  CodigoVerificacionEntity? codigo,
  double letra = 1,
}) async {
  tester.view.physicalSize = pantalla;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  // Sin `vm.dispose()`: usa el plugin nativo de notificaciones. Acá el VM no
  // se suscribe a nada, así que no hay nada que liberar.
  final vm = _buildVm(estado);
  var tapado = EdgeInsets.zero;
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: pantalla,
          textScaler: TextScaler.linear(letra),
        ),
        child: Scaffold(
          body: TripLayout(
            emergency: const SizedBox(),
            map: (_, covered) {
              tapado = covered;
              return const SizedBox.expand();
            },
            status: TripInfoStatus(vm: vm, codigoVerificacion: codigo),
            sheet: TripInfoCard(
              vm: vm,
              onChat: () {},
              onHelp: () {},
              codigoVerificacion: codigo,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return tapado;
}

void main() {
  setUpAll(setupFirebaseForTests);

  const pantallas = <String, Size>{
    'pequeña': Size(360, 640),
    'iPhone SE': Size(375, 667),
    'iPhone 14': Size(390, 844),
    'tablet': Size(800, 1280),
  };

  pantallas.forEach((nombre, size) {
    testWidgets('$nombre: con el código cabe sin deslizar y deja mapa', (
      tester,
    ) async {
      final tapado = await _mostrar(
        tester,
        pantalla: size,
        estado: SolicitudEstado.enCamino,
        codigo: _codigo,
      );
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(TripLayout),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scroll.position.maxScrollExtent, 0);
      // La letra de las pruebas es más ancha que la real: es el peor caso.
      expect(size.height - tapado.vertical, greaterThanOrEqualTo(150));
    });
  });

  testWidgets('con la letra del sistema ampliada no se desborda', (
    tester,
  ) async {
    await _mostrar(tester, pantalla: const Size(360, 640), letra: 1.6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('esperando: cuánto falta, chat y ayuda', (tester) async {
    await _mostrar(tester);
    expect(find.text('Tu conductor llega en'), findsOneWidget);
    expect(find.text('Calculando…'), findsOneWidget);
    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Ayuda'), findsOneWidget);
  });

  testWidgets('llegó: avisa con el nombre y muestra el código', (tester) async {
    await _mostrar(tester, estado: SolicitudEstado.enCamino, codigo: _codigo);
    expect(find.text('Juan ya llegó por ti'), findsOneWidget);
    expect(find.text('Tu código de este viaje'), findsOneWidget);
    expect(find.text('Calculando…'), findsNothing);
  });

  testWidgets('en ruta: destino y ayuda, sin chat', (tester) async {
    await _mostrar(tester, estado: SolicitudEstado.enRuta);
    expect(find.text('Vas hacia tu destino'), findsOneWidget);
    expect(find.text('Cl. 7 # 29-14'), findsOneWidget);
    expect(find.text('Ayuda'), findsOneWidget);
    expect(find.text('Chat'), findsNothing);
  });
}
