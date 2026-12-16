import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/core/constants/estado_contraoferta.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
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
  TripRequestFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _ref(String id) =>
      _db.collection('solicitudes').doc(id);

  static String _status(Map<String, dynamic> data) => SolicitudEstado.normalize(
    (data['estado'] ?? data['status'] ?? '').toString(),
  );

  static double? _double(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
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

  /// Acepta la oferta de [driverId] revalidándola contra el documento
  /// fresco: el conductor pudo retirarla o cambiarla un instante antes.
  Future<void> acceptOffer(String id, String driverId) {
    final ref = _ref(id);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        throw const AppException('La solicitud ya no está disponible.');
      }
      final data = snap.data() ?? <String, dynamic>{};
      final status = _status(data);
      if (status == SolicitudEstado.asignado ||
          status == SolicitudEstado.cancelado) {
        throw const AppException('La solicitud ya no está disponible.');
      }
      final offers = data['contraofertas'];
      final raw = offers is Map ? offers[driverId] : null;
      if (raw is! Map ||
          raw['estado']?.toString() != EstadoContraoferta.pendienteCliente) {
        throw const AppException(
          'Esa oferta ya no está disponible, el conductor la retiró.',
        );
      }
      final fare = _double(raw['valor']);
      if (fare == null) {
        throw const AppException('Esa oferta ya no es válida.');
      }
      final driver = raw['conductor'] is Map
          ? Map<String, dynamic>.from(raw['conductor'] as Map)
          : <String, dynamic>{'id': driverId};

      tx.set(ref, {
        'estado': SolicitudEstado.asignado,
        'conductor': driver,
        'valorServicioPropuesto': fare,
        'estadoContraoferta': EstadoContraoferta.aceptadaCliente,
        'updatedAt': FieldValue.serverTimestamp(),
        'fechaAceptacionContraoferta': FieldValue.serverTimestamp(),
        'tarifa': {
          'total': fare,
          'propuestaCliente': fare,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        'contraoferta': {
          'estado': EstadoContraoferta.aceptadaCliente,
          'valor': fare,
          'conductor': driver,
          'respondedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        'contraofertas': FieldValue.delete(),
      }, SetOptions(merge: true));
    });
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
  Future<void> cancel(String id) => _ref(id).update({
    'estado': SolicitudEstado.cancelado,
    'cancelledAt': FieldValue.serverTimestamp(),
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
