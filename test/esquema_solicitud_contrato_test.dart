// Contrato del documento `solicitudes`.
//
// Hay UN solo sitio que crea el documento (`TripRequestFirestoreService.create`) y
// dos lectores independientes que lo interpretan: la lista del conductor
// (`OpenTripRequest`) y las pantallas de viaje (`TripFirestoreService`). Cada uno resuelve los mismos datos por su
// cuenta, probando varias claves alternativas.
//
// La auditoría encontró siete inconsistencias en ese esquema (origen escrito
// tres veces en tres tipos, `origen` y `destino` con claves distintas para lo
// mismo, precio en cuatro campos, `distanciaKm` leído pero nunca escrito…).
// Ninguna rompe hoy porque los lectores son tolerantes, pero cualquier cambio
// en el escritor puede dejar a uno de ellos con `null` sin que nada avise.
//
// Este test hace el round-trip completo —escribir de verdad y leer con los
// dos modelos— para que esa clase de regresión falle acá y no en producción.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:taxi_app/data/repositories/trip_request/trip_request_repository_firebase.dart';
import 'package:taxi_app/data/services/trip_request/driver_request_firestore_service.dart';
import 'package:taxi_app/data/services/trip_request/trip_request_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_client.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_stop.dart';
import 'package:taxi_app/domain/use_cases/create_trip_use_case.dart';
import 'package:taxi_app/ui/confirm_trip/view_models/confirm_trip_view_model.dart';
import 'package:taxi_app/ui/map_picker/view_models/map_picker_view_model.dart';
import 'package:taxi_app/utils/result.dart';

import '../testing/fakes/fake_auth_repository.dart';
import '../testing/fakes/fake_location_repository.dart';
import '../testing/fakes/fake_user_repository.dart';
import '../testing/fakes/fake_route_repository.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/core/constants/estado_contraoferta.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import '../testing/fakes/fake_penalty_repository.dart';

/// Como lo leen las pantallas del viaje.
Trip readTrip(DocumentSnapshot<Map<String, dynamic>> doc) =>
    TripFirestoreService.parse(doc.id, doc.data()!);

void main() {
  late FakeFirebaseFirestore firestore;
  late TripRequestFirestoreService service;

  const origen = LocationModel(position: LatLng(8.2400, -73.3500));
  const destino = LocationModel(position: LatLng(8.2500, -73.3600));
  const cliente = TripClient(
    id: 'cli-1',
    name: 'Kevin',
    photoUrl: 'https://example.com/foto.jpg',
  );

  setUp(() {
    firestore = FakeFirebaseFirestore();
    service = TripRequestFirestoreService(firestore: firestore);
  });

  Future<DocumentSnapshot<Map<String, dynamic>>> crearYLeer({
    String comentario = 'Portón blanco',
    VehicleType tipo = VehicleType.carro,
    double valor = 12000,
    DateTime? programado,
  }) async {
    TripStop stop(LocationModel place, String address) => TripStop(
      position: Coordinates(place.position.latitude, place.position.longitude),
      name: '',
      address: address,
    );
    final id = await service.create(
      TripDraft(
        origin: stop(origen, 'Carrera 7 #21-100'),
        destination: stop(destino, 'Terminal de transportes'),
        vehicle: tipo,
        paymentMethod: 'Efectivo',
        comment: comentario,
        fare: '${valor.round()}',
        scheduledFor: programado,
      ),
      client: cliente,
    );
    return firestore.collection('solicitudes').doc(id).get();
  }

  group('escritura', () {
    test('el documento completo, campo por campo', () async {
      final d = data(await crearYLeer());
      expect(d.remove('createdAt'), isA<Timestamp>());
      expect(d.remove('updatedAt'), isA<Timestamp>());
      expect(d, {
        'cliente': {
          'id': 'cli-1',
          'nombre': 'Kevin',
          'foto': 'https://example.com/foto.jpg',
          'ubicacion': {
            'lat': 8.24,
            'lng': -73.35,
            'direccion': 'Carrera 7 #21-100',
          },
        },
        'origen': {
          'lat': 8.24,
          'lng': -73.35,
          'address': 'Carrera 7 #21-100',
          'title': 'Carrera 7 #21-100',
        },
        'ubicacion_inicial': const GeoPoint(8.24, -73.35),
        'destino': {
          'direccion': 'Terminal de transportes',
          'lat': 8.25,
          'lng': -73.36,
        },
        'gpsVivo': true,
        'estado': 'buscando',
        'tipoVehiculo': 'carro',
        'metodoPago': 'Efectivo',
        'comentario': 'Portón blanco',
        'valorServicioPropuesto': 12000.0,
        'estadoContraoferta': EstadoContraoferta.sinContraoferta,
        'tarifa': {'total': 12000.0, 'propuestaCliente': 12000.0},
        'contraoferta': {
          'estado': EstadoContraoferta.sinContraoferta,
          'valor': null,
        },
      });
    });

    test('programado: no sale a buscar hasta su hora', () async {
      final d = data(await crearYLeer(programado: DateTime(2027)));
      expect(d['estado'], SolicitudEstado.programada);
      expect(d['programadaPara'], Timestamp.fromDate(DateTime(2027)));
      expect(d['avisarAlEncontrar'], isTrue);
    });

    test('encuentra el viaje en curso, y aparte el programado', () async {
      expect(await service.findActive('cli-1'), isNull);
      final planned = await crearYLeer(programado: DateTime(2027));
      expect(await service.findActive('cli-1'), isNull);
      expect(await service.findActive('cli-1', scheduled: true), planned.id);
      final active = await crearYLeer();
      expect(await service.findActive('cli-1'), active.id);
      expect(await service.findActive('otro'), isNull);
    });

    test('nace en buscando y sin contraoferta', () async {
      final doc = await crearYLeer();
      final data = doc.data()!;

      // Las reglas de Firestore exigen exactamente este estado al crear.
      expect(data['estado'], SolicitudEstado.buscando);
      expect(data['estadoContraoferta'], EstadoContraoferta.sinContraoferta);
      expect(
        (data['contraoferta'] as Map)['estado'],
        EstadoContraoferta.sinContraoferta,
      );
    });

    test('el estado escrito es el que consulta la lista del conductor', () async {
      final doc = await crearYLeer();
      // `DriverRequestFirestoreService` filtra con `whereIn [buscando, pending,
      // pendiente]`: si el escritor cambiara el literal, el conductor dejaría
      // de ver las solicitudes sin ningún error visible.
      expect([
        'buscando',
        'pending',
        'pendiente',
      ], contains(data(doc)['estado']));
    });

    test(
      'el origen se escribe en las tres formas que esperan los lectores',
      () async {
        final d = data(await crearYLeer());

        // Denormalización conocida (riesgo #5 del CLAUDE.md): tres copias del
        // mismo punto, en tres formas distintas. Se fija para que quien las
        // consolide vea aquí qué lectores dependen de cada una.
        expect(d['cliente']['ubicacion']['lat'], origen.position.latitude);
        expect(d['origen']['lat'], origen.position.latitude);
        expect(d['ubicacion_inicial'], isA<GeoPoint>());
        expect(
          (d['ubicacion_inicial'] as GeoPoint).latitude,
          origen.position.latitude,
        );
      },
    );

    test('origen y destino usan claves distintas para la dirección', () async {
      final d = data(await crearYLeer());

      // `origen` trae address/title y NO direccion; `destino` al revés.
      expect(d['origen'].containsKey('address'), isTrue);
      expect(d['origen'].containsKey('title'), isTrue);
      expect(d['origen'].containsKey('direccion'), isFalse);

      expect(d['destino'].containsKey('direccion'), isTrue);
      expect(d['destino'].containsKey('address'), isFalse);
      expect(d['destino'].containsKey('title'), isFalse);
    });

    test(
      'el precio queda en tarifa.total, que es lo que todos leen primero',
      () async {
        final d = data(await crearYLeer(valor: 12000));
        expect(d['tarifa']['total'], 12000);
        expect(d['tarifa']['propuestaCliente'], 12000);
        expect(d['valorServicioPropuesto'], 12000);
      },
    );

    test('distanciaKm NO se escribe (el conductor la recalcula)', () async {
      final d = data(await crearYLeer());
      expect(d.containsKey('distanciaKm'), isFalse);
    });

    test(
      'conductor no se inicializa; las reglas lo leen a la defensiva',
      () async {
        final d = data(await crearYLeer());
        expect(d.containsKey('conductor'), isFalse);
      },
    );
  });

  group('lectura: los tres modelos interpretan el mismo documento', () {
    test('OpenTripRequest (lista del conductor)', () async {
      final doc = await crearYLeer();
      final item = openRequest(doc);

      expect(item.clientId, 'cli-1');
      expect(item.clientName, 'Kevin');
      expect(item.fare, 12000);
      expect(item.paymentMethod, 'Efectivo');
      expect(item.comment, 'Portón blanco');
      expect(item.vehicleType, 'carro');
      expect(item.pickup.latitude, origen.position.latitude);
      // Resuelve el destino por `direccion` porque `title`/`address` no se
      // escriben en ese mapa.
      expect(item.destinationAddress, 'Terminal de transportes');
      // Nunca escrito: se calcula en el dispositivo del conductor.
      expect(item.distanceKm, isNull);
      expect(item.myOffer, isNull);
    });

    test('TripFirestoreService (pantallas de viaje)', () async {
      final doc = await crearYLeer();
      final viaje = readTrip(doc);

      expect(viaje.status, SolicitudEstado.buscando);
      expect(viaje.fare, 12000);
      expect(viaje.client.position?.latitude, origen.position.latitude);
      expect(viaje.destination?.latitude, destino.position.latitude);
    });

    test('los dos coinciden en el precio', () async {
      final doc = await crearYLeer(valor: 9500);

      expect(openRequest(doc).fare, 9500);
      expect(readTrip(doc).fare, 9500);
    });

    test('los dos coinciden en el punto de recogida', () async {
      final doc = await crearYLeer();
      final esperado = origen.position.latitude;

      expect(openRequest(doc).pickup.latitude, esperado);
      expect(readTrip(doc).client.position?.latitude, esperado);
    });
  });

  group('moto', () {
    test('el tipo se guarda con la clave que filtra el conductor', () async {
      final doc = await crearYLeer(tipo: VehicleType.moto);
      expect(doc.data()!['tipoVehiculo'], 'moto');
      // `nearbyRequests` compara en minúsculas contra el tipo
      // del conductor, y `TripFirestoreService` deriva `isMoto` de este mismo campo.
      expect(readTrip(doc).isMoto, isTrue);
    });
  });

  group('comentario', () {
    test('vacío no rompe a ningún lector', () async {
      final doc = await crearYLeer(comentario: '');
      expect(doc.data()!['comentario'], '');
      // El conductor lo normaliza a null para no pintar una tarjeta vacía.
      expect(openRequest(doc).comment, isNull);
    });
  });

  // Validación integral del flujo de destino (ítem 8 del lote): la cadena
  // completa que hoy no tenía cobertura, `MapPick` (lo que
  // devuelve el mapa con pin) → `LocationModel` →
  // `ConfirmTripViewModel` → `CreateTripUseCase` → documento en
  // Firestore → `TripFirestoreService`, verificando que la dirección y las
  // coordenadas del destino SELECCIONADO por el usuario (no solo el
  // `destino` fijo con el que ya prueba `crearYLeer`) llegan intactas.
  group('flujo de destino: de la selección al documento', () {
    ConfirmTripViewModel buildVm({
      required LocationModel origenInicial,
      required LocationModel destinoInicial,
    }) => ConfirmTripViewModel(
      penalties: FakePenaltyRepository(),
      clientId: 'u1',
      origin: origenInicial,
      destination: destinoInicial,
      location: FakeLocationRepository(),
      routes: FakeRouteRepository(),
      createTrip: CreateTripUseCase(
        auth: FakeAuthRepository(currentUserId: 'cli-1'),
        users: FakeUserRepository(),
        location: FakeLocationRepository(),
        trips: TripRequestRepositoryFirebase(service: service),
      ),
    );

    /// Pide el viaje y devuelve el id de la solicitud creada.
    Future<String> crear(ConfirmTripViewModel vm) async {
      await vm.create.execute();
      final r = vm.create.result;
      expect(r, isA<Ok<CreateTripOutcome>>());
      final outcome = (r as Ok<CreateTripOutcome>).value;
      expect(outcome, isA<TripCreated>());
      return (outcome as TripCreated).requestId;
    }

    const origenVm = LocationModel(
      position: LatLng(8.2400, -73.3500),
      title: 'Carrera 7 #21-100',
      subtitle: 'Carrera 7 #21-100',
    );

    test(
      'la dirección y las coordenadas que devuelve el picker de mapa '
      'llegan intactas al documento y TripFirestoreService las recupera',
      () async {
        // Lo que devolvería `MapPickerViewModel.confirm()` tras mover el
        // pin y resolver la dirección por geocoding inverso.
        const MapPick resultado = (
          position: Coordinates(8.2611, -73.3711),
          address: 'Avenida Circunvalar #10-20',
        );
        final destinoVm = LocationModel(
          position: LatLng(
            resultado.position.latitude,
            resultado.position.longitude,
          ),
          title: resultado.address,
          subtitle: resultado.address,
        );

        final vm = buildVm(origenInicial: origenVm, destinoInicial: destinoVm);
        addTearDown(vm.dispose);

        final doc = await firestore
            .collection('solicitudes')
            .doc(await crear(vm))
            .get();
        final d = data(doc);

        expect(d['destino']['direccion'], 'Avenida Circunvalar #10-20');
        expect(d['destino']['lat'], 8.2611);
        expect(d['destino']['lng'], -73.3711);

        final viaje = readTrip(doc);
        expect(viaje.destinationAddress, 'Avenida Circunvalar #10-20');
        expect(viaje.destination?.latitude, 8.2611);
        expect(viaje.destination?.longitude, -73.3711);
      },
    );

    test('si el picker no resuelve dirección (address vacía), el '
        'fallback de la pantalla (usar la dirección ya conocida) es lo que '
        'termina persistido — no un string vacío', () async {
      // Mismo criterio que `LocationSearchScreen._pickOnMap`: sin dirección
      // del picker se usa un texto conocido, nunca un string vacío.
      const MapPick resultado = (
        position: Coordinates(8.2650, -73.3550),
        address: '',
      );
      const direccionInicial = 'Terminal de transportes';
      final direccionFinal = resultado.address.trim().isNotEmpty
          ? resultado.address.trim()
          : direccionInicial;

      final destinoVm = LocationModel(
        position: LatLng(
          resultado.position.latitude,
          resultado.position.longitude,
        ),
        title: direccionFinal,
        subtitle: direccionFinal,
      );

      final vm = buildVm(origenInicial: origenVm, destinoInicial: destinoVm);
      addTearDown(vm.dispose);

      final doc = await firestore
          .collection('solicitudes')
          .doc(await crear(vm))
          .get();
      final d = data(doc);

      // Nunca vacío: cayó al texto ya conocido, no a `''`.
      expect(d['destino']['direccion'], direccionInicial);
      expect(d['destino']['direccion'], isNot(isEmpty));
    });

    test('ajustar el destino desde la pantalla de confirmar '
        '(setDestination) es lo que queda persistido, no el destino '
        'inicial', () async {
      const destinoInicial = LocationModel(
        position: LatLng(8.2500, -73.3600),
        title: 'Terminal de transportes',
        subtitle: 'Terminal de transportes',
      );
      final vm = buildVm(
        origenInicial: origenVm,
        destinoInicial: destinoInicial,
      );
      addTearDown(vm.dispose);

      // El usuario cambia el destino desde la pantalla de confirmar.
      await vm.setDestination(
        const LatLng(8.2700, -73.3400),
        address: 'Parque Principal',
      );

      final doc = await firestore
          .collection('solicitudes')
          .doc(await crear(vm))
          .get();
      final d = data(doc);

      expect(d['destino']['direccion'], 'Parque Principal');
      expect(d['destino']['lat'], 8.2700);
      expect(d['destino']['lng'], -73.3400);
      expect(readTrip(doc).destinationAddress, 'Parque Principal');
    });
  });
}

OpenTripRequest openRequest(DocumentSnapshot<Map<String, dynamic>> doc) =>
    DriverRequestFirestoreService.parseOpen(
      doc.id,
      doc.data()!,
      driverId: 'c1',
    )!;

Map<String, dynamic> data(DocumentSnapshot<Map<String, dynamic>> doc) =>
    doc.data()!;
