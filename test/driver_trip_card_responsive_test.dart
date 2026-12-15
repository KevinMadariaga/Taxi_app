import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/entidades/participante_viaje_entity.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/entidades/viaje_entity.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/repositorios/viaje_repository.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/casos_uso/actualizar_estado_viaje_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/casos_uso/watch_viaje_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/presentacion/controladores/chat_controller.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/datos/fuentes/ruta_datasource.dart';
import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/casos_uso/generar_codigo_verificacion_usecase.dart';
import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/casos_uso/validar_codigo_verificacion_usecase.dart';
import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/entidades/codigo_verificacion_entity.dart';
import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/repositorios/codigo_verificacion_repository.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/datos/fuentes/driver_ubicacion_datasource.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/datos/fuentes/navegacion_externa_datasource.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/dominio/casos_uso/cancelar_viaje_conductor_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/dominio/casos_uso/finalizar_viaje_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/dominio/casos_uso/iniciar_ruta_destino_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/dominio/casos_uso/reportar_llegada_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/presentacion/viewmodels/viaje_conductor_viewmodel.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/presentacion/widgets/driver_trip_card/driver_trip_card.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';

import 'test_helpers/firebase_test_setup.dart';

/// La hoja del conductor mide lo que su contenido: en cualquier pantalla cabe
/// sin deslizar y el mapa conserva espacio.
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

class _FakeCodigoRepository implements CodigoVerificacionRepository {
  @override
  Future<CodigoVerificacionEntity?> obtenerCodigo(String viajeId) async => null;

  @override
  Stream<CodigoVerificacionEntity?> watchCodigo(String viajeId) =>
      const Stream.empty();

  @override
  Future<void> guardarCodigo(
    String viajeId,
    CodigoVerificacionEntity codigo,
  ) async {}

  @override
  Future<void> marcarValidado(String viajeId) async {}

  @override
  Future<void> incrementarIntentoFallido(String viajeId) async {}
}

const _cliente = ParticipanteViajeEntity(
  id: 'u1',
  nombre: 'Ana',
  fotoUrl: '',
  fotoVehiculoUrl: '',
  placaVehiculo: '',
  calificacion: 5,
  totalCalificaciones: 3,
  direccion: 'Calle de recogida 123',
  ubicacion: LatLng(4.61, -74.07),
);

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

ViajeConductorViewModel _buildVm([String estado = SolicitudEstado.enRuta]) {
  final viajeRepo = _FakeViajeRepository();
  final codigoRepo = _FakeCodigoRepository();
  final actualizar = ActualizarEstadoViajeUseCase(viajeRepo);
  final vm = ViajeConductorViewModel(
    viajeId: 'v1',
    conductorId: 'c1',
    watchViaje: WatchViajeUseCase(viajeRepo),
    actualizarEstado: actualizar,
    reportarLlegada: ReportarLlegadaUseCase(
      actualizarEstado: actualizar,
      generarCodigo: GenerarCodigoVerificacionUseCase(codigoRepo),
    ),
    iniciarRutaDestino: IniciarRutaDestinoUseCase(
      actualizarEstado: actualizar,
      validarCodigo: ValidarCodigoVerificacionUseCase(codigoRepo),
    ),
    finalizarViaje: FinalizarViajeUseCase(actualizar),
    cancelarViaje: CancelarViajeConductorUseCase(viajeRepo),
    ubicacionDatasource: DriverUbicacionDatasource(),
    rutaDatasource: RutaDatasource(),
    navegacionDatasource: NavegacionExternaDatasource(),
    chatController: ChatController(
      viajeId: 'v1',
      currentUserId: 'c1',
      otherPartyLabel: 'cliente',
    ),
  );
  vm.viaje = ViajeEntity(
    id: 'v1',
    estado: estado,
    valorServicio: 11000,
    metodoPago: 'Efectivo',
    cliente: _cliente,
    conductor: _conductor,
    destino: const DestinoViajeEntity(
      direccion: 'Destino',
      ubicacion: LatLng(4.65, -74.05),
    ),
    updatedAt: DateTime(2026, 1, 1),
  );
  return vm;
}

/// Muestra la pantalla y devuelve lo que tapan la tarjeta y la hoja.
Future<EdgeInsets> _mostrar(
  WidgetTester tester, {
  Size pantalla = const Size(390, 844),
  String estado = SolicitudEstado.enRuta,
  double letra = 1,
}) async {
  tester.view.physicalSize = pantalla;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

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
            status: DriverTripStatus(vm: vm),
            sheet: DriverTripCard(
              vm: vm,
              onChat: () {},
              onDetails: () {},
              onReportarLlegada: () {},
              onComenzarRuta: () {},
              onTerminarViaje: () {},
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
    testWidgets('$nombre: la hoja cabe sin deslizar y deja mapa', (
      tester,
    ) async {
      final tapado = await _mostrar(tester, pantalla: size);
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

  testWidgets('recogida: a quién, dónde y chat; sin el cobro', (tester) async {
    await _mostrar(tester, estado: SolicitudEstado.asignado);
    expect(find.text('Recoge a Ana'), findsOneWidget);
    expect(find.text('Calle de recogida 123'), findsOneWidget);
    expect(find.text('Destino'), findsNothing);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Cobras en efectivo'), findsNothing);
  });

  testWidgets('a bordo: destino y cuánto cobrar; sin chat', (tester) async {
    await _mostrar(tester);
    expect(find.text('Lleva a Ana a su destino'), findsOneWidget);
    expect(find.text('Destino'), findsOneWidget);
    expect(find.text('Calle de recogida 123'), findsNothing);
    expect(find.text('Cobras en efectivo'), findsOneWidget);
    expect(find.text(r'$11.000'), findsOneWidget);
    expect(find.text('Chat'), findsNothing);
  });
}
