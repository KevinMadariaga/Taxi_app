import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/core/constants/estado_contraoferta.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/data/services/driver_status/driver_status_firestore_service.dart';
import 'package:taxi_app/data/services/trip_request/driver_request_firestore_service.dart';
import 'package:taxi_app/data/services/functions/callable.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
import 'package:taxi_app/domain/models/trip_client.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// `solicitudes/{id}` mientras el cliente busca conductor. Las escrituras
/// que pueden chocar con un conductor aceptando van en transacción y releen
/// el estado del servidor: con escrituras planas, el cliente reabría viajes
/// ya asignados o cancelaba uno que un conductor acababa de tomar.
///
/// Claves y valores idénticos a los de la app publicada: los leen versiones
/// viejas y las Cloud Functions.
class TripRequestFirestoreService {
  TripRequestFirestoreService({
    FirebaseFirestore? firestore,
    CallFunction? call,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _call = call;

  final FirebaseFirestore _db;
  final CallFunction? _call;

  DocumentReference<Map<String, dynamic>> _ref(String id) =>
      _db.collection('solicitudes').doc(id);

  static String _status(Map<String, dynamic> data) => SolicitudEstado.normalize(
    (data['estado'] ?? data['status'] ?? '').toString(),
  );

  static double? _double(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static const _onTripStatuses = [
    SolicitudEstado.asignado,
    SolicitudEstado.enEspera,
    SolicitudEstado.enCamino,
    SolicitudEstado.enRuta,
  ];

  // 'pending'/'pendiente': sinónimos viejos de `buscando`.
  static const _activeStatuses = [
    SolicitudEstado.buscando,
    'pending',
    'pendiente',
    ..._onTripStatuses,
  ];

  /// Le pregunta al servidor, no a la copia del teléfono: sin red, la copia
  /// vacía diría "no hay ninguno" y se crearía otro viaje. [onTripOnly]: solo
  /// un viaje con conductor, sin la búsqueda abierta (004 RF-24).
  Future<String?> findActive(
    String clientId, {
    bool scheduled = false,
    bool onTripOnly = false,
  }) async {
    final found = await _db
        .collection('solicitudes')
        .where('cliente.id', isEqualTo: clientId)
        .where(
          'estado',
          whereIn: scheduled
              ? const [SolicitudEstado.programada]
              : onTripOnly
              ? _onTripStatuses
              : _activeStatuses,
        )
        .limit(1)
        .get(const GetOptions(source: Source.server));
    return found.docs.firstOrNull?.id;
  }

  /// Crea la solicitud y devuelve su id. Es el único sitio que crea el
  /// documento: el origen y el precio van repetidos porque cada lector usa
  /// una clave distinta (`esquema_solicitud_contrato_test`).
  ///
  /// En transacción (004 RF-8): lee la llave y la identidad del servidor y,
  /// sin red, falla en el acto en vez de quedar en cola. Si no puede pedir,
  /// lanza [IdentityRequiredException] con el estado y no crea nada.
  Future<String> create(TripDraft draft, {required TripClient client}) async {
    final TripDraft(:origin, :destination, :scheduledFor) = draft;
    final fare =
        double.tryParse(draft.fare.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    final lat = origin.position.latitude;
    final lng = origin.position.longitude;
    final ref = _db.collection('solicitudes').doc();
    final data = <String, dynamic>{
      'cliente': {
        'id': client.id,
        'nombre': client.name,
        'foto': client.photoUrl,
        'ubicacion': {'lat': lat, 'lng': lng, 'direccion': origin.address},
      },
      'origen': {
        'lat': lat,
        'lng': lng,
        'address': origin.address,
        'title': origin.address,
      },
      'ubicacion_inicial': GeoPoint(lat, lng),
      'destino': {
        'direccion': destination.address,
        'lat': destination.position.latitude,
        'lng': destination.position.longitude,
      },
      'estado': scheduledFor == null
          ? SolicitudEstado.buscando
          : SolicitudEstado.programada,
      if (scheduledFor != null) ...{
        'programadaPara': Timestamp.fromDate(scheduledFor),
        // Cuando salga a buscar, el pasajero no va a estar mirando la pantalla.
        'avisarAlEncontrar': true,
      },
      'tipoVehiculo': draft.vehicle.firestoreKey,
      'metodoPago': draft.paymentMethod,
      'comentario': draft.comment,
      'valorServicioPropuesto': fare,
      'estadoContraoferta': EstadoContraoferta.sinContraoferta,
      'createdAt': FieldValue.serverTimestamp(),
      // Esta app lee la posición del conductor en `vivo/posicion`; sin la
      // marca, el conductor la escribe en la solicitud.
      'gpsVivo': true,
      'updatedAt': FieldValue.serverTimestamp(),
      'tarifa': {'total': fare, 'propuestaCliente': fare},
      'contraoferta': {
        'estado': EstadoContraoferta.sinContraoferta,
        'valor': null,
      },
    };
    final config = _db.collection('config').doc('clientes');
    final identity = _db.collection('conductores_estado').doc(client.id);
    try {
      await _db.runTransaction((tx) async {
        final requirement = await tx.get(config);
        final blocked = _blockedBy(
          requirement,
          _requires(requirement) ? await tx.get(identity) : null,
        );
        if (blocked != null) throw IdentityRequiredException(blocked);
        tx.set(ref, data);
      });
    } on FirebaseException catch (e) {
      // La llave o la identidad cambiaron entre la lectura y la escritura:
      // se vuelve a preguntar para no dar un error genérico (D-5).
      if (e.code != 'permission-denied') rethrow;
      const server = GetOptions(source: Source.server);
      final blocked = _blockedBy(
        await config.get(server),
        await identity.get(server),
      );
      if (blocked != null) throw IdentityRequiredException(blocked);
      rethrow;
    }
    return ref.id;
  }

  static bool _requires(DocumentSnapshot<Map<String, dynamic>> config) =>
      config.data()?['exigirIdentidad'] == true;

  /// Estado que impide pedir, o `null` si puede (sin la llave, apagada).
  static IdentityState? _blockedBy(
    DocumentSnapshot<Map<String, dynamic>> config,
    DocumentSnapshot<Map<String, dynamic>>? identity,
  ) {
    if (!_requires(config)) return null;
    final state = DriverStatusFirestoreService.identityState(
      identity?.data()?['identidad'],
    );
    return state == IdentityState.verified ? null : state;
  }

  /// `null` cuando el documento ya no existe.
  Stream<TripSearch?> watch(String id) => _ref(id).snapshots().map((snap) {
    final data = snap.data();
    return snap.exists && data != null ? parse(data) : null;
  });

  /// Lectura del documento con las mismas variantes que acepta la app.
  static TripSearch parse(Map<String, dynamic> data) {
    final tarifa = data['tarifa'];
    final fare =
        (tarifa is Map ? _double(tarifa['total']) : null) ??
        _double(data['valorServicioPropuesto']) ??
        _double(data['valor']) ??
        0;
    final destino = data['destino'];
    Coordinates? destination;
    if (destino is Map && destino['lat'] is num && destino['lng'] is num) {
      destination = Coordinates(
        (destino['lat'] as num).toDouble(),
        (destino['lng'] as num).toDouble(),
      );
    }
    final notified = data['conductoresNotificados'];
    final views = data['vistasConductores'];
    return TripSearch(
      status: _status(data),
      fare: fare,
      vehicle: '${data['tipoVehiculo'] ?? ''}'.toLowerCase() == 'moto'
          ? VehicleType.moto
          : VehicleType.carro,
      destination: destination,
      notifiedDrivers: notified is num ? notified.toInt() : null,
      driverViews: views is num ? views.toInt() : 0,
      notifyWhenFound: data['avisarAlEncontrar'] == true,
      offers: _offers(data['contraofertas']),
    );
  }

  static List<Counteroffer> _offers(dynamic raw) {
    if (raw is! Map) return const [];
    final offers = <Counteroffer>[];
    raw.forEach((key, value) {
      if (value is! Map) return;
      if (value['estado']?.toString() != EstadoContraoferta.pendienteCliente) {
        return;
      }
      final fare = _double(value['valor']);
      if (fare == null) return;
      final driver = value['conductor'] is Map
          ? Map<String, dynamic>.from(value['conductor'] as Map)
          : const <String, dynamic>{};
      final stamp = value['createdAt'];
      final rating =
          _double(
            driver['calificacionPromedio'] ??
                driver['calificacion'] ??
                driver['rating'],
          ) ??
          0;
      final count =
          driver['totalCalificaciones'] ??
          driver['totalRatings'] ??
          driver['ratingCount'];
      offers.add(
        Counteroffer(
          driverId:
              driver['id']?.toString() ??
              value['conductorId']?.toString() ??
              key.toString(),
          driverName:
              driver['nombre']?.toString() ??
              value['conductorNombre']?.toString() ??
              'Conductor',
          driverPhoto:
              driver['foto']?.toString() ?? driver['fotoUrl']?.toString(),
          plate: driver['placa']?.toString(),
          fare: fare,
          createdAt: stamp is Timestamp ? stamp.toDate() : null,
          rating: rating.clamp(0, 5).toDouble(),
          ratingCount: count is num ? count.toInt() : 0,
        ),
      );
    });
    return offers;
  }

  /// No recalcula el valor: vehículo y valor se cambian por separado.
  Future<void> setVehicle(String id, VehicleType vehicle) => _ref(id).set({
    'tipoVehiculo': vehicle.firestoreKey,
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  /// Escribe solo si sigue en `buscando`: como `set` plano, si un conductor
  /// aceptaba en ese instante, reabría un viaje ya asignado y otro conductor
  /// podía tomarlo también.
  Future<void> _setIfSearching(String id, Map<String, dynamic> changes) {
    final ref = _ref(id);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists ||
          _status(snap.data() ?? {}) != SolicitudEstado.buscando) {
        throw const AppException('La solicitud ya no está disponible.');
      }
      tx.set(ref, changes, SetOptions(merge: true));
    });
  }

  /// Nueva oferta del cliente: descarta las contraofertas pendientes.
  Future<void> changeFare(String id, double fare) => _setIfSearching(id, {
    'valorServicioPropuesto': fare,
    'estado': SolicitudEstado.buscando,
    'estadoContraoferta': EstadoContraoferta.sinContraoferta,
    'updatedAt': FieldValue.serverTimestamp(),
    'tarifa': {
      'total': fare,
      'propuestaCliente': fare,
      'updatedAt': FieldValue.serverTimestamp(),
    },
    'contraoferta': {
      'estado': EstadoContraoferta.sinContraoferta,
      'valor': null,
      'updatedAt': FieldValue.serverTimestamp(),
    },
    'contraofertas': FieldValue.delete(),
  });

  /// Acepta la oferta de [driverId]. Lo decide y lo escribe el servidor
  /// (`aceptarContraoferta`, spec 001 D-1): revisa que la oferta siga en pie
  /// y que el conductor todavía pueda tomar el viaje (saldo, pausa, otra
  /// carrera). Al cliente no se le dice por qué: solo que ya no está.
  Future<void> acceptOffer(String id, String driverId) async {
    try {
      await DriverRequestFirestoreService.invoke(_call, 'aceptarContraoferta', {
        'solicitudId': id,
        'conductorId': driverId,
      });
    } on RequestUnavailableException {
      throw const OfferUnavailableException();
    }
  }

  /// Rechaza la oferta de [driverId]. En transacción: un rechazo que llegara
  /// después de aceptar marcaba como rechazada la contraoferta de un viaje
  /// ya asignado.
  Future<void> rejectOffer(String id, String driverId) {
    final ref = _ref(id);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists ||
          _status(snap.data() ?? {}) != SolicitudEstado.buscando) {
        throw const AppException('La solicitud ya no admite rechazos.');
      }
      tx.update(ref, {
        'contraofertas.$driverId': FieldValue.delete(),
        // El campo único legacy, para que no vuelva a avisar.
        'contraoferta.estado': EstadoContraoferta.rechazadaCliente,
      });
    });
  }

  /// Cancelación del cliente. El documento no se borra: las reglas lo
  /// prohíben y sin Point-in-Time Recovery un borrado no se recupera.
  ///
  /// Con `cancelledBy`: si un conductor aceptó un instante antes, desde la
  /// comisión las reglas solo dejan cancelar un viaje asignado si lo dice.
  Future<void> cancel(String id) => _ref(id).update({
    'estado': SolicitudEstado.cancelado,
    'cancelledAt': FieldValue.serverTimestamp(),
    'cancelledBy': 'cliente',
  });

  /// Cancela por inactividad solo si sigue en `buscando`. Devuelve `null` si
  /// canceló, o el estado encontrado si no (un conductor pudo aceptar justo
  /// antes y el cliente no debe salir de ese viaje).
  Future<String?> cancelForInactivity(String id) {
    final ref = _ref(id);
    return _db.runTransaction<String?>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return SolicitudEstado.cancelado;
      final status = _status(snap.data() ?? {});
      if (status != SolicitudEstado.buscando) return status;
      tx.set(ref, {
        'estado': SolicitudEstado.cancelado,
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancelReason': 'inactividad',
      }, SetOptions(merge: true));
      return null;
    });
  }

  /// Viajes de [clientId] que siguen andando sin su pantalla abierta, el más
  /// próximo primero.
  Stream<List<PendingTrip>> watchPending(String clientId) => _db
      .collection('solicitudes')
      .where('cliente.id', isEqualTo: clientId)
      .where(
        'estado',
        whereIn: const [
          SolicitudEstado.programada,
          SolicitudEstado.buscando,
          SolicitudEstado.asignado,
        ],
      )
      .snapshots()
      .map(
        (snap) =>
            [for (final doc in snap.docs) ?parsePending(doc.id, doc.data())]
              ..sort(
                (a, b) => (a.scheduledFor ?? DateTime(0)).compareTo(
                  b.scheduledFor ?? DateTime(0),
                ),
              ),
      );

  /// `null` si no es de los que muestra el inicio: una búsqueda sin "Avísame"
  /// tiene su propia pantalla abierta, y desde ahí se llega solo al viaje.
  static PendingTrip? parsePending(String id, Map<String, dynamic> data) {
    final notify = data['avisarAlEncontrar'] == true;
    final kind = switch (_status(data)) {
      SolicitudEstado.programada => PendingTripKind.scheduled,
      SolicitudEstado.buscando when notify => PendingTripKind.searching,
      SolicitudEstado.asignado when notify => PendingTripKind.driverFound,
      _ => null,
    };
    if (kind == null) return null;
    final destino = data['destino'];
    final scheduled = data['programadaPara'];
    return PendingTrip(
      id: id,
      kind: kind,
      destination: destino is Map
          ? '${destino['title'] ?? destino['address'] ?? destino['direccion'] ?? ''}'
          : '',
      scheduledFor: scheduled is Timestamp ? scheduled.toDate() : null,
    );
  }

  /// Cancela un viaje del inicio, solo si sigue programado o buscando: un
  /// conductor pudo aceptarlo un instante antes.
  Future<void> cancelPending(String id) {
    final ref = _ref(id);
    return _db.runTransaction((tx) async {
      final status = _status((await tx.get(ref)).data() ?? const {});
      if (status == SolicitudEstado.cancelado) return;
      if (status != SolicitudEstado.programada &&
          status != SolicitudEstado.buscando) {
        throw const AppException(
          'Un conductor acaba de aceptar este viaje. Puedes cancelarlo desde '
          'la pantalla del viaje.',
        );
      }
      tx.update(ref, {
        'estado': SolicitudEstado.cancelado,
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancelledBy': 'cliente',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// "Avísame cuando haya un conductor": el servidor la deja seguir hasta
  /// 30 min aunque el cliente no esté mirando.
  Future<void> enableNotify(String id) => _ref(id).update({
    'avisarAlEncontrar': true,
    'updatedAt': FieldValue.serverTimestamp(),
  });
}
