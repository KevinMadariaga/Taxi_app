import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taxi_app/caracteristicas/viaje_conductor/datos/fuentes/conductor_perfil_datasource.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/datos/fuentes/driver_ubicacion_datasource.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/presentacion/viewmodels/viaje_conductor_viewmodel.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';

import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';

import '../testing/fakes/fake_route_repository.dart';
import '../testing/fakes/fake_trip_alerts_repository.dart';
import '../testing/fakes/fake_trip_chat_repository.dart';
import '../testing/fakes/fake_trip_repository.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/utils/result.dart';
import '../testing/fakes/fake_external_apps_repository.dart';
import 'test_helpers/firebase_test_setup.dart';

/// Cobertura de los guards del viaje del conductor: el flujo "Ya llegué al
/// punto → modal de espera → PIN → en ruta → terminar". Antes no había
/// ningún test de este viewmodel.

const _participante = TripParty(
  id: 'x',
  name: 'Ana',
  rating: 5,
  ratingCount: 1,
  address: 'Calle 1',
  position: Coordinates(4.60, -74.08),
);

Trip _viaje(
  String estado, {
  DateTime? esperaIniciadaEn,
  String metodoPago = '',
}) => Trip(
  id: 'v1',
  status: estado,
  client: _participante,
  driver: _participante,
  destinationAddress: 'Destino',
  destination: const Coordinates(4.65, -74.05),
  waitingSince: esperaIniciadaEn,
  paymentMethod: metodoPago,
);

class _Fixture {
  _Fixture({DateTime Function()? now}) {
    vm = ViajeConductorViewModel(
      viajeId: 'v1',
      conductorId: 'c1',
      trips: trips,
      routes: routes,
      externalApps: FakeExternalAppsRepository(),
      now: now,
      perfilDatasource: ConductorPerfilDatasource(
        firestore: FakeFirebaseFirestore(),
      ),
      ubicacionDatasource: DriverUbicacionDatasource(),
      chat: TripChatViewModel(
        tripId: 'v1',
        currentUserId: 'c1',
        otherPartyLabel: 'cliente',
        chats: FakeTripChatRepository(),
        alerts: FakeTripAlertsRepository(),
      ),
    );
  }

  final trips = FakeTripRepository();
  final routes = FakeRouteRepository();
  late final ViajeConductorViewModel vm;
}

void main() {
  // Los tests no llaman `vm.dispose()`: ese `dispose` invoca
  // `NotificacionesServicio.cancelAll`, que sin el plugin nativo lanza
  // `LateInitializationError` (es un `late static` del platform interface, no
  // un MethodChannel mockeable). Acá el VM nunca abre stream ni tracking.
  setUpAll(setupFirebaseForTests);

  group('reportarLlegada', () {
    test('si falla, avisa y se puede reintentar', () async {
      final f = _Fixture();
      f.trips.fail = true;

      await f.vm.reportarLlegada();
      expect(f.vm.hasReportedArrival, isFalse);
      expect(f.vm.isSendingArrival, isFalse);
      expect(f.vm.errorText, contains('No se pudo reportar la llegada'));

      f.trips.fail = false;
      await f.vm.reportarLlegada();
      expect(f.vm.hasReportedArrival, isTrue);
      expect(f.trips.statuses, [SolicitudEstado.enEspera]);
    });

    test('no se dispara dos veces con doble tap', () async {
      final f = _Fixture();
      await Future.wait([f.vm.reportarLlegada(), f.vm.reportarLlegada()]);
      expect(f.trips.statuses, [SolicitudEstado.enEspera]);
    });
  });

  group('modal de espera vs. sheet del PIN', () {
    test('mientras el PIN está abierto la modal de espera no vuelve', () async {
      final f = _Fixture();
      // El viaje arranca en `asignado` para que la transición a `en espera`
      // sea real: un `notifyListeners()` pelado NO alcanza — el que reabría
      // la modal era `_handleEstadoTransition`, y sin cambio de estado ese
      // camino ni se ejecuta (el test anterior pasaba con y sin el fix).
      f.trips.emit(_viaje(SolicitudEstado.asignado));
      await f.vm.init();
      await pumpEventQueue();

      f.vm.abrirIngresoCodigo();
      expect(f.vm.codigoSheetVisible, isTrue);
      expect(f.vm.waitingModalVisible, isFalse);

      // Llega el snapshot con el estado que dispara la modal de espera,
      // justo con el sheet del PIN abierto.
      f.trips.emit(_viaje(SolicitudEstado.enEspera));
      await pumpEventQueue();

      expect(
        f.vm.waitingModalVisible,
        isFalse,
        reason: 'la modal se reabrió encima del sheet del PIN',
      );
    });

    test('al descartar el PIN sin validar, la modal de espera vuelve', () {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.enCamino);

      f.vm.abrirIngresoCodigo();
      f.vm.cerrarIngresoCodigo();

      expect(f.vm.codigoSheetVisible, isFalse);
      expect(f.vm.waitingModalVisible, isTrue);
      // `en camino` = el cliente ya confirmó: se puede arrancar de inmediato.
      expect(f.vm.waitingCanStartTrip, isTrue);
    });

    test('con el PIN validado la modal no vuelve aunque el snapshot siga '
        'en camino (taparía el aviso "Vamos al destino")', () {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.enCamino);

      f.vm.abrirIngresoCodigo();
      f.vm.cerrarIngresoCodigo(validado: true);

      expect(f.vm.codigoSheetVisible, isFalse);
      expect(f.vm.waitingModalVisible, isFalse);
    });

    test('volver del PIN no reinicia el plazo de 180 s', () {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.enEspera);
      f.vm.waitingRemainingSeconds = 42;

      f.vm.abrirIngresoCodigo();
      f.vm.cerrarIngresoCodigo();

      expect(f.vm.waitingRemainingSeconds, 42);
    });

    test('en estado terminal el PIN no revive la modal', () {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.cancelado);

      f.vm.abrirIngresoCodigo();
      f.vm.cerrarIngresoCodigo();

      expect(f.vm.waitingModalVisible, isFalse);
    });
  });

  group('temporizador de espera: ancla de servidor', () {
    test('con esperaIniciadaEn ya escrito en el pasado, arranca en el '
        'remanente real y no en 180', () async {
      final ahora = DateTime(2026, 1, 1, 12, 0, 30);
      final f = _Fixture(now: () => ahora);
      // `init()` PRIMERO: el fake usa un `StreamController.broadcast`, así
      // que un `emitir()` antes de suscribirse (antes de `init()`) se
      // pierde sin avisar — el listener todavía no existe.
      await f.vm.init();
      // Snapshot en `asignado` para que la transición a `en espera` sea
      // real — mismo motivo que el primer test del grupo anterior.
      f.trips.emit(_viaje(SolicitudEstado.asignado));
      await pumpEventQueue();

      f.trips.emit(
        _viaje(
          SolicitudEstado.enEspera,
          esperaIniciadaEn: DateTime(2026, 1, 1, 12, 0, 0),
        ),
      );
      await pumpEventQueue();

      // 30s ya transcurridos según el ancla -> quedan 150, no 180.
      expect(f.vm.waitingRemainingSeconds, 150);
    });

    test('la deriva del timer local de 1s se corrige en cada snapshot '
        'mientras la modal sigue contando', () async {
      var ahora = DateTime(2026, 1, 1, 12, 0, 30);
      final f = _Fixture(now: () => ahora);
      await f.vm.init();
      f.trips.emit(_viaje(SolicitudEstado.asignado));
      await pumpEventQueue();

      final inicio = DateTime(2026, 1, 1, 12, 0, 0);
      f.trips.emit(_viaje(SolicitudEstado.enEspera, esperaIniciadaEn: inicio));
      await pumpEventQueue();
      expect(f.vm.waitingRemainingSeconds, 150);

      // Otro snapshot llega más tarde sin que el ESTADO cambie (p. ej. un
      // ping GPS del propio conductor, que escribe en la misma
      // solicitud) — el remanente se resincroniza contra el ancla real
      // en vez de seguir solo el conteo local.
      ahora = DateTime(2026, 1, 1, 12, 1, 0);
      f.trips.emit(_viaje(SolicitudEstado.enEspera, esperaIniciadaEn: inicio));
      await pumpEventQueue();
      expect(f.vm.waitingRemainingSeconds, 120);
    });
  });

  group('cambio de método de pago avisa al conductor', () {
    test(
      'un segundo snapshot con otro método levanta el aviso pendiente',
      () async {
        final f = _Fixture();
        await f.vm.init();
        f.trips.emit(_viaje(SolicitudEstado.asignado, metodoPago: 'Efectivo'));
        await pumpEventQueue();
        expect(f.vm.cambioMetodoPagoPendiente, isFalse);

        f.trips.emit(_viaje(SolicitudEstado.asignado, metodoPago: 'Nequi'));
        await pumpEventQueue();

        expect(f.vm.cambioMetodoPagoPendiente, isTrue);
        expect(f.vm.metodoPagoAvisado, 'Nequi');

        f.vm.consumirAvisoCambioMetodoPago();
        expect(f.vm.cambioMetodoPagoPendiente, isFalse);
      },
    );

    test(
      'mismo valor con distinta capitalización no cuenta como cambio',
      () async {
        final f = _Fixture();
        await f.vm.init();
        f.trips.emit(_viaje(SolicitudEstado.asignado, metodoPago: 'Efectivo'));
        await pumpEventQueue();

        f.trips.emit(_viaje(SolicitudEstado.asignado, metodoPago: 'EFECTIVO'));
        await pumpEventQueue();

        expect(f.vm.cambioMetodoPagoPendiente, isFalse);
      },
    );

    test('el primer snapshot (línea base) nunca cuenta como cambio', () async {
      final f = _Fixture();
      await f.vm.init();
      f.trips.emit(_viaje(SolicitudEstado.asignado, metodoPago: 'Nequi'));
      await pumpEventQueue();

      expect(f.vm.cambioMetodoPagoPendiente, isFalse);
    });
  });

  group('validarCodigoRecogida', () {
    test('un segundo intento concurrente devuelve enProceso y no escribe dos '
        'veces', () async {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.enCamino);
      f.trips.code = '1234';

      final primero = f.vm.validarCodigoRecogida('1234');
      final segundo = f.vm.validarCodigoRecogida('1234');

      expect(
        (await segundo as Ok<PickupCodeResult>).value,
        PickupCodeResult.inProgress,
      );
      expect(
        (await primero as Ok<PickupCodeResult>).value,
        PickupCodeResult.correct,
      );
      expect(f.trips.statuses, [SolicitudEstado.enRuta]);
    });
  });

  group('finalizarViaje', () {
    test('el doble tap escribe una sola vez', () async {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.enRuta);

      await Future.wait([f.vm.finalizarViaje(), f.vm.finalizarViaje()]);

      expect(f.trips.statuses, [SolicitudEstado.completado]);
      expect(f.vm.isFinalizandoViaje, isFalse);
    });

    test(
      'un fallo deja mensaje de error en vez de perderse en silencio',
      () async {
        final f = _Fixture();
        f.vm.viaje = _viaje(SolicitudEstado.enRuta);
        f.trips.fail = true;

        await f.vm.finalizarViaje();

        expect(f.vm.errorText, contains('No se pudo terminar el viaje'));
        expect(f.vm.isFinalizandoViaje, isFalse);
      },
    );

    test('limpiarError borra el mensaje una vez mostrado', () async {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.enRuta);
      f.trips.fail = true;

      await f.vm.finalizarViaje();
      expect(f.vm.errorText, isNotNull);

      f.vm.limpiarError();
      expect(f.vm.errorText, isNull);
    });
  });

  group('la solicitud desaparece ya aceptada', () {
    Future<_Fixture> abierto() async {
      final f = _Fixture();
      await f.vm.init();
      return f;
    }

    test('el cliente la canceló antes de que abriera el viaje', () async {
      late _Fixture f;
      // El aviso local usa plugins que aquí no existen: su fallo no cuenta.
      await runZonedGuarded(() async {
        f = await abierto();
        f.trips.emit(_viaje(SolicitudEstado.cancelado));
        await pumpEventQueue();
      }, (_, _) {});
      expect(f.vm.debeSalir, isTrue);
      expect(f.vm.mensajeSalida, contains('El cliente canceló'));
    });

    test('la borraron con el viaje abierto', () async {
      final f = await abierto();
      f.trips.emit(_viaje(SolicitudEstado.asignado));
      await pumpEventQueue();
      f.trips.emit(_viaje(''));
      await pumpEventQueue();
      expect(f.vm.debeSalir, isTrue);
      expect(f.vm.mensajeSalida, isNotNull);
    });

    test('la borraron y las reglas cortan la lectura', () async {
      final f = await abierto();
      f.trips.emitError(const TripUnavailableException());
      await pumpEventQueue();
      expect(f.vm.debeSalir, isTrue);
      // Sin el texto técnico de Firestore.
      expect('${f.vm.errorText}', isNot(contains('cargar el viaje')));
    });

    test('un primer dato vacío o un corte de red no sacan del viaje', () async {
      final f = await abierto();
      f.trips.emit(_viaje(''));
      f.trips.emitError(Exception('unavailable'));
      await pumpEventQueue();
      expect(f.vm.debeSalir, isFalse);
    });
  });

  group('cancelarViaje (conductor)', () {
    test('marca cancelledBy conductor con el motivo, una sola vez', () async {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.enRuta);

      await Future.wait([
        f.vm.cancelarViaje('El cliente no aparece'),
        f.vm.cancelarViaje('El cliente no aparece'),
      ]);

      expect(f.trips.cancellations, [
        (by: 'conductor', reason: 'El cliente no aparece'),
      ]);
      expect(f.vm.isCancelandoViaje, isFalse);
    });

    test('al llegar el snapshot cancelado sale con mensaje propio', () async {
      final f = _Fixture();
      await f.vm.init();
      // Después de `init`: el stream del fake es broadcast y descarta lo que
      // se emite sin oyente.
      f.trips.emit(_viaje(SolicitudEstado.asignado));
      await pumpEventQueue();

      await f.vm.cancelarViaje('Otro motivo');
      expect(f.trips.cancellations, hasLength(1));
      f.trips.emit(_viaje(SolicitudEstado.cancelado));
      await pumpEventQueue();

      expect(f.vm.debeSalir, isTrue);
      expect(f.vm.mensajeSalida, contains('Cancelaste el viaje'));
    });

    test('un fallo deja error y permite reintentar', () async {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.asignado);
      f.trips.fail = true;

      await f.vm.cancelarViaje('Otro motivo');

      expect(f.vm.errorText, contains('No se pudo cancelar el viaje'));
      expect(f.vm.puedeCancelarViaje, isTrue);
    });

    test('no se cancela un viaje ya terminado', () async {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.completado);

      await f.vm.cancelarViaje('Otro motivo');

      expect(f.trips.cancellations, isEmpty);
      expect(f.vm.puedeCancelarViaje, isFalse);
    });
  });

  group('puedeTerminarViaje', () {
    // Gate de cercanía para "Terminar viaje" (60 m O ETA <= 5 min) — sin esto
    // el botón quedaba tocable apenas arrancaba el tramo al destino, mucho
    // antes de llegar de verdad. Fail-open SOLO sin destino: esa falla es
    // permanente y dejaría el viaje imposible de cerrar. Sin ubicación del
    // conductor el gate se mantiene, porque esa falla se resuelve sola con el
    // próximo ping de GPS.
    test('true sin viaje cargado', () {
      final f = _Fixture();
      expect(f.vm.puedeTerminarViaje, isTrue);
    });

    test('false si falta la ubicación del conductor pero hay destino', () {
      final f = _Fixture();
      const sinUbicacion = TripParty(
        id: 'x',
        name: 'Ana',
        rating: 5,
        ratingCount: 1,
        address: 'Calle 1',
      );
      f.vm.viaje = Trip(
        id: 'v1',
        status: SolicitudEstado.enRuta,
        client: _participante,
        driver: sinUbicacion,
        destinationAddress: 'Destino',
        destination: const Coordinates(4.65, -74.05),
      );

      expect(f.vm.puedeTerminarViaje, isFalse);
    });

    test('true si el destino no trae coordenadas', () {
      final f = _Fixture();
      f.vm.viaje = Trip(
        id: 'v1',
        status: SolicitudEstado.enRuta,
        client: _participante,
        driver: _participante,

        // `destino` guardado como GeoPoint o sin lat/lng en Firestore
        // (`viaje_model._destinoFromMap` lo deja en null).
      );

      expect(f.vm.puedeTerminarViaje, isTrue);
    });

    test('false lejos del destino y sin ETA resuelto', () {
      final f = _Fixture();
      // `_participante` (conductor incluido) está en LatLng(4.60, -74.08),
      // a varios km del destino LatLng(4.65, -74.05) de `_viaje`.
      f.vm.viaje = _viaje(SolicitudEstado.enRuta);

      expect(f.vm.puedeTerminarViaje, isFalse);
    });

    test('false lejos del destino y con ETA todavía largo', () {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.enRuta);
      f.vm.eta = const Duration(minutes: 12);

      expect(f.vm.puedeTerminarViaje, isFalse);
    });

    // El ETA del tramo de recogida vale casi cero (el conductor acababa de
    // llegar al cliente). Sin progreso medible NO puede habilitar solo: si
    // no, el botón quedaba tocable al instante en todos los viajes.
    test('false con ETA corto heredado pero sin avance medible', () {
      final f = _Fixture();
      f.vm.viaje = _viaje(SolicitudEstado.enRuta);
      f.vm.eta = const Duration(minutes: 1);

      expect(f.vm.puedeTerminarViaje, isFalse);
    });

    test('true a pocos metros del destino', () {
      final f = _Fixture();
      final conductorCerca = TripParty(
        id: _participante.id,
        name: _participante.name,
        rating: _participante.rating,
        ratingCount: _participante.ratingCount,
        address: _participante.address,
        // ~7-8m del destino LatLng(4.65, -74.05) — dentro del radio de 60m.
        position: const Coordinates(4.65005, -74.05005),
      );
      f.vm.viaje = Trip(
        id: 'v1',
        status: SolicitudEstado.enRuta,
        client: _participante,
        driver: conductorCerca,
        destinationAddress: 'Destino',
        destination: const Coordinates(4.65, -74.05),
      );

      expect(f.vm.puedeTerminarViaje, isTrue);
    });
  });

  // La política sola, sin viewmodel: es la parte con reglas de negocio y la
  // única forma de cubrir el caso "progreso medible", que en el fixture nunca
  // se da sin emitir un viaje.
  group('evaluarCierreDeTramo', () {
    bool evaluar({
      required double metros,
      Duration? eta,
      double progreso = 0,
      bool medible = false,
    }) => ViajeConductorViewModel.evaluarCierreDeTramo(
      distanciaMetros: metros,
      eta: eta,
      progreso: progreso,
      progresoMedible: medible,
    );

    test('lejos y sin ETA: bloqueado', () {
      expect(evaluar(metros: 4000), isFalse);
    });

    test('lejos con ETA largo: bloqueado', () {
      expect(evaluar(metros: 4000, eta: const Duration(minutes: 12)), isFalse);
    });

    // El agujero que cierra el progreso: viaje corto (o ETA heredado del
    // tramo de recogida) habilitaría el botón sin haberse movido.
    test('ETA corto sin avance: bloqueado aunque sea medible', () {
      expect(
        evaluar(
          metros: 4000,
          eta: const Duration(minutes: 3),
          progreso: 0.05,
          medible: true,
        ),
        isFalse,
      );
    });

    test('ETA corto con el tramo ya recorrido: habilitado', () {
      expect(
        evaluar(
          metros: 900,
          eta: const Duration(minutes: 3),
          progreso: 0.82,
          medible: true,
        ),
        isTrue,
      );
    });

    test('dentro del radio con el tramo recorrido: habilitado', () {
      expect(evaluar(metros: 45, progreso: 0.95, medible: true), isTrue);
    });

    // Viaje corto: a 45 m del destino todavía falta el 40% del camino, así
    // que el porcentaje manda sobre el radio fijo.
    test('dentro del radio pero a mitad de un viaje corto: bloqueado', () {
      expect(evaluar(metros: 45, progreso: 0.4, medible: true), isFalse);
    });

    // Sin ruta resuelta no se puede exigir avance: decide la cercanía sola,
    // para no dejar el viaje imposible de cerrar.
    test('progreso no medible: decide el radio', () {
      expect(evaluar(metros: 45), isTrue);
      expect(evaluar(metros: 4000), isFalse);
    });

    test('progreso no medible: el ETA no alcanza por sí solo', () {
      expect(evaluar(metros: 4000, eta: const Duration(minutes: 1)), isFalse);
    });

    // Reabrir la app parado al lado del destino rebaselinea el tramo desde
    // ahí: el progreso queda en ~0 sin que nadie se haya movido. Si el
    // baseline corto contara como medible, el viaje quedaría imposible de
    // cerrar — el conductor no tiene botón de cancelar.
    test('baseline corto no se exige: a 30 m con progreso 0, habilitado', () {
      expect(evaluar(metros: 30, progreso: 0, medible: false), isTrue);
    });
  });

  // El piso de baseline vive en el viewmodel y solo se alcanza recorriendo el
  // camino real: emitir un snapshot `en ruta` con una ruta que sí resuelve,
  // para que `_refreshRouteIfNeeded` fije `_distanciaInicialTramo`. Sin esto
  // el piso no lo tocaba ningún test — bajarlo a 0 dejaba la suite en verde.
  group('piso del baseline del tramo', () {
    /// Viaje con el conductor a [metrosDelDestino] del destino, ya en ruta.
    Trip viajeEnRuta({required double gradosDeSeparacion}) {
      final conductor = TripParty(
        id: _participante.id,
        name: _participante.name,
        rating: _participante.rating,
        ratingCount: _participante.ratingCount,
        address: _participante.address,
        position: Coordinates(4.65 + gradosDeSeparacion, -74.05),
      );
      return Trip(
        id: 'v1',
        status: SolicitudEstado.enRuta,
        client: _participante,
        driver: conductor,
        destinationAddress: 'Destino',
        destination: const Coordinates(4.65, -74.05),
      );
    }

    /// Emite el viaje y deja que el listener resuelva la ruta.
    Future<void> correr(_Fixture f, Trip viaje) async {
      await f.vm.init();
      f.trips.emit(viaje);
      await pumpEventQueue();
    }

    // ~33 m de separación: el baseline queda MUY por debajo del piso de
    // 200 m. Es el caso de reabrir la app parado al lado del destino — el
    // progreso arranca en 0 sin que nadie se haya movido, y exigirlo dejaría
    // el viaje imposible de cerrar.
    test(
      'baseline corto: manda la cercanía, el viaje se puede cerrar',
      () async {
        final f = _Fixture();
        await correr(f, viajeEnRuta(gradosDeSeparacion: 0.0003));

        expect(f.vm.progresoTramo, 0);
        expect(f.vm.puedeTerminarViaje, isTrue);
      },
    );

    // ~1.1 km: baseline por encima del piso, así que el progreso sí manda y
    // el conductor recién llegado al arranque del tramo no puede cerrar.
    test('baseline largo: se exige avance real', () async {
      final f = _Fixture();
      await correr(f, viajeEnRuta(gradosDeSeparacion: 0.01));

      expect(f.vm.progresoTramo, 0);
      expect(f.vm.puedeTerminarViaje, isFalse);
    });

    // Con la ruta resuelta, distancia y ETA salen los dos de la polilínea:
    // mostrarlos con métricas distintas dejaba una distancia que no explicaba
    // ese tiempo.
    test('distancia y ETA quedan ambos definidos por la ruta', () async {
      final f = _Fixture();
      await correr(f, viajeEnRuta(gradosDeSeparacion: 0.01));

      expect(f.vm.distanceMeters, isNotNull);
      expect(f.vm.eta, isNotNull);
      expect(f.vm.distanceText, isNot('--'));
      expect(f.vm.etaText, isNot('--'));
    });
  });
}
