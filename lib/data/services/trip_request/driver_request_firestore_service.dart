import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/core/constants/estado_contraoferta.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/utils/calificacion_conductor.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';

/// `solicitudes` desde el lado del conductor: las que buscan, aceptar y
/// contraofertar.
///
/// Claves y valores idénticos a los de la app publicada: los leen versiones
/// viejas, las reglas y las Cloud Functions.
class DriverRequestFirestoreService {
  DriverRequestFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('solicitudes');

  static String _status(Map<String, dynamic> data) => SolicitudEstado.normalize(
    (data['estado'] ?? data['status'] ?? '').toString(),
  );

  /// Solicitudes en búsqueda. Descarta las que no traen cliente o recogida.
  Stream<List<OpenTripRequest>> watchOpen(String driverId) => _requests
      .where(
        'estado',
        whereIn: [SolicitudEstado.buscando, 'pending', 'pendiente'],
      )
      // Lo guardado en el teléfono son las búsquedas de la última vez: se
      // espera al servidor. Sin los cambios de metadatos no avisaría cuando
      // el servidor confirma exactamente lo mismo.
      .snapshots(includeMetadataChanges: true)
      .skipWhile((snap) => snap.metadata.isFromCache)
      .map(
        (snap) => [
          for (final doc in snap.docs)
            ?parseOpen(doc.id, doc.data(), driverId: driverId),
        ],
      );

  /// Id de la solicitud activa asignada a este conductor (la aceptó él o el
  /// cliente aceptó su contraoferta). Filtrado por estado en el servidor:
  /// sin eso descargaba el historial completo del conductor.
  Stream<String?> watchAssigned(String driverId) => _requests
      .where('conductor.id', isEqualTo: driverId)
      .where(
        'estado',
        whereIn: const [
          SolicitudEstado.asignado,
          SolicitudEstado.enEspera,
          SolicitudEstado.enCamino,
          SolicitudEstado.enRuta,
        ],
      )
      .snapshots()
      .map((snap) => snap.docs.firstOrNull?.id);

  Stream<RequestAvailability> watchAvailability(String id, String driverId) =>
      _requests.doc(id).snapshots().map((snap) {
        final data = snap.data();
        if (!snap.exists || data == null) {
          return RequestAvailability.unavailable;
        }
        final status = _status(data);
        if (status == SolicitudEstado.cancelado) {
          return RequestAvailability.cancelledByClient;
        }
        if (!SolicitudEstado.isSesionActiva(status) &&
            !SolicitudEstado.isTerminal(status)) {
          return RequestAvailability.open;
        }
        // Solo es mía si el conductor asignado soy yo: sin comprobarlo, todo
        // conductor con la tarjeta abierta terminaba en el viaje que ganó otro.
        final driver = data['conductor'];
        final assignedId = driver is Map
            ? (driver['id'] ?? driver['uid'])?.toString()
            : null;
        return assignedId == driverId && status == SolicitudEstado.asignado
            ? RequestAvailability.assignedToMe
            : RequestAvailability.unavailable;
      });

  /// Acepta en una sola transacción: revalida membresía y estado contra el
  /// servidor, asigna el viaje y saca al conductor de los disponibles.
  Future<void> accept(
    String id, {
    required DriverProfile driver,
    Coordinates? position,
  }) {
    final ref = _requests.doc(id);
    final driverRef = _db.collection('usuarios').doc(driver.id);
    return _guard(
      () => _db.runTransaction((tx) async {
        final driverData = (await tx.get(driverRef)).data() ?? const {};
        // La membresía pudo vencer con la pantalla abierta.
        final expires = driverData['membresiaVence'];
        final active =
            '${driverData['membresia'] ?? ''}'.toLowerCase() == 'activa' &&
            !(expires is Timestamp &&
                expires.toDate().isBefore(DateTime.now()));
        if (!active) throw const MembershipInactiveException();

        final snap = await tx.get(ref);
        _requireSearching(snap);
        tx.update(ref, {
          'estado': SolicitudEstado.asignado,
          'conductor': _driverPayload(driver, driverData, position),
          'estadoContraoferta': EstadoContraoferta.sinContraoferta,
          'contraoferta': {
            'estado': EstadoContraoferta.sinContraoferta,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          'fecha de aceptacion conductor': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        // Se borra la posición publicada en vez de poner `disponible: false`:
        // `disponible` es la intención del conductor y apagarla lo dejaría
        // desconectado después de cada viaje. El inicio la vuelve a publicar.
        tx.delete(_db.collection('conductores_conectados').doc(driver.id));
      }),
    );
  }

  Future<void> sendCounteroffer(
    String id, {
    required double fare,
    required DriverProfile driver,
    Coordinates? position,
  }) async {
    // Perfil fresco: el nombre y la placa se congelan en la solicitud. Sin
    // él se sigue con lo que hay en memoria.
    Map<String, dynamic> driverData = const {};
    try {
      driverData =
          (await _db.collection('usuarios').doc(driver.id).get()).data() ??
          const {};
    } catch (_) {}

    final ref = _requests.doc(id);
    final offer = {
      'estado': EstadoContraoferta.pendienteCliente,
      'valor': fare,
      'conductor': _driverPayload(driver, driverData, position),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await _guard(
      () => _db.runTransaction((tx) async {
        // Solo en `buscando`: una oferta sobre un viaje ya en camino lo
        // devolvía a la búsqueda.
        _requireSearching(await tx.get(ref));
        tx.set(ref, {
          'estado': SolicitudEstado.buscando,
          'estadoContraoferta': EstadoContraoferta.pendienteCliente,
          'updatedAt': FieldValue.serverTimestamp(),
          // Campo único legacy, para versiones viejas.
          'contraoferta': offer,
          'contraofertas': {driver.id: offer},
        }, SetOptions(merge: true));
      }),
    );
  }

  /// "N conductores vieron tu solicitud". Las reglas exigen sumar de a uno.
  Future<void> markSeen(String id) => _guard(
    () => _requests.doc(id).update({
      'vistasConductores': FieldValue.increment(1),
    }),
  );

  /// Promedio de los viajes completados, para conductores calificados antes
  /// de que el servidor lo consolidara en su perfil.
  Future<({double average, int count})> ratingFromTrips(String driverId) async {
    final snap = await _requests
        .where('conductor.id', isEqualTo: driverId)
        .get();
    final rating = resolverCalificacionConductor(null, [
      for (final doc in snap.docs)
        if (_status(doc.data()) == SolicitudEstado.completado) doc.data(),
    ]);
    return (average: rating.promedio, count: rating.total);
  }

  static void _requireSearching(DocumentSnapshot<Map<String, dynamic>> snap) {
    if (!snap.exists ||
        _status(snap.data() ?? const {}) != SolicitudEstado.buscando) {
      throw const RequestUnavailableException();
    }
  }

  /// Si la solicitud ya salió de "buscando", las reglas cortan el acceso con
  /// `permission-denied` en vez de devolver el documento; si la borraron,
  /// `not-found`.
  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'not-found') {
        throw const RequestUnavailableException();
      }
      rethrow;
    }
  }

  /// Copia del conductor que queda en la solicitud. Manda [fresh] (recién
  /// leído de `usuarios/{uid}`): el cliente veía nombres viejos cuando se
  /// usaba el estado en memoria.
  static Map<String, dynamic> _driverPayload(
    DriverProfile driver,
    Map<String, dynamic> fresh,
    Coordinates? position,
  ) {
    String? text(List<String> keys) =>
        _firstText([for (final k in keys) fresh[k]]);
    final firstName = text(['nombre']);
    final name = firstName == null
        ? driver.name
        : [
            firstName,
            ?text(['apellido']),
          ].join(' ');
    final photo = text(['foto', 'fotoUrl', 'photoUrl']) ?? driver.photoUrl;
    final vehiclePhoto =
        text(['fotoVehiculo', 'vehiclePhotoUrl']) ?? driver.vehiclePhotoUrl;
    // Al pagar por Nequi o transferencia, el cliente ve el número aquí.
    final payments = PaymentAccounts.fromMap(fresh['pagos']);
    return {
      'id': driver.id,
      'nombre': name,
      if ((photo ?? '').isNotEmpty) 'foto': photo,
      'placa': text(['placa']) ?? driver.plate ?? '',
      'modeloVehiculo': text(['modeloVehiculo']) ?? '',
      'colorVehiculo': text(['colorVehiculo']) ?? '',
      if (position != null) 'lat': position.latitude,
      if (position != null) 'lng': position.longitude,
      if ((vehiclePhoto ?? '').isNotEmpty) 'fotoVehiculo': vehiclePhoto,
      'calificacionPromedio': driver.rating,
      'totalCalificaciones': driver.ratingCount,
      if (!payments.isEmpty) 'pagos': payments.toMap(),
    };
  }

  /// Lee el documento con todas las variantes de claves que existen en
  /// producción. `null` si no trae cliente o punto de recogida.
  static OpenTripRequest? parseOpen(
    String id,
    Map<String, dynamic> data, {
    required String driverId,
  }) {
    if (_status(data) != SolicitudEstado.buscando) return null;
    final client = _map(data['cliente']);
    final clientPlace = _map(client['ubicacion']);
    final origin = _map(data['origen']);
    final destination = _map(data['destino']);
    final rating = _map(data['calificacion']);

    // Misma lista que `extractClienteId` en `functions/index.js`: de este id
    // sale la clave con la que se retira el aviso "Solicitud entrante".
    final clientId = _firstText([
      client['id'],
      client['uid'],
      client['clienteId'],
      data['clienteId'],
      data['userId'],
      data['cliente_id'],
      data['id_cliente'],
    ]);
    final pickup =
        _point(clientPlace) ??
        _point(data['ubicacion_inicial']) ??
        _point(origin);
    if (clientId == null ||
        pickup == null ||
        pickup == const Coordinates(0, 0)) {
      return null;
    }

    return OpenTripRequest(
      id: id,
      clientId: clientId,
      pickup: pickup,
      clientName: _firstText([
        client['nombre'],
        client['name'],
        data['clienteNombre'],
        data['cliente_name'],
        data['nombre_cliente'],
      ]),
      clientPhotoUrl: _firstText([
        client['foto'],
        client['fotoUrl'],
        client['photoUrl'],
        client['imagen'],
        data['clienteFoto'],
        data['cliente_foto'],
      ]),
      pickupAddress: _firstText([
        origin['title'],
        origin['address'],
        origin['direccion'],
        origin['address_text'],
        clientPlace['address'],
        clientPlace['direccion'],
        data['direccion'],
        data['direccion_recoger'],
        data['direccion_origen'],
        data['ubicacion_text'],
      ]),
      destination: _point(data['destino']),
      destinationAddress: _firstText([
        destination['title'],
        destination['address'],
        destination['direccion'],
      ]),
      paymentMethod: _firstText([
        data['metodo'],
        data['metodoPago'],
        data['metodo_pago'],
      ]),
      comment: _comment([
        data['comentario'],
        data['comentarioCliente'],
        data['comentario_cliente'],
        data['comentarioCalificacion'],
        rating['comentario'],
        rating['comentarioCalificacion'],
        rating['comentario_cliente'],
        client['comentario'],
        client['comentarioCalificacion'],
      ]),
      fare:
          _double(_map(data['tarifa'])['total']) ??
          _double(data['valorServicioPropuesto']) ??
          _double(data['valor']),
      // Solo la propia: `contraoferta` guarda la última de CUALQUIER
      // conductor y se mostraba como "Tu contraoferta".
      myOffer: _double(_map(_map(data['contraofertas'])[driverId])['valor']),
      vehicleType: _firstText([data['tipoVehiculo']])?.toLowerCase(),
    );
  }

  static Map<String, dynamic> _map(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : const {};

  static double? _double(Object? value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');

  static Coordinates? _point(Object? value) {
    if (value is GeoPoint) return Coordinates(value.latitude, value.longitude);
    final map = _map(value);
    final lat = _double(map['lat'] ?? map['latitude']);
    final lng = _double(map['lng'] ?? map['longitude'] ?? map['longitud']);
    return lat == null || lng == null ? null : Coordinates(lat, lng);
  }

  static String? _firstText(List<Object?> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  static String? _comment(List<Object?> values) {
    const empty = {'null', 'sin comentario', 'ninguno', 'n/a', 'na', '-'};
    return _firstText([
      for (final v in values)
        if (!empty.contains(v?.toString().trim().toLowerCase())) v,
    ]);
  }
}
