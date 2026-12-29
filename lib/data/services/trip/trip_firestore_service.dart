import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';

/// `solicitudes/{id}` con el viaje en curso, y su código de recogida
/// (`verificacion`, en el mismo documento).
///
/// Claves y valores idénticos a los de la app publicada: los leen versiones
/// viejas y las Cloud Functions.
class TripFirestoreService {
  TripFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _trips =>
      _db.collection('solicitudes');

  DocumentReference<Map<String, dynamic>> _trip(String tripId) =>
      _trips.doc(tripId);

  /// Viajes en curso con la posición en `vivo/posicion` (los pidió una app que
  /// la sabe leer: `gpsVivo`).
  final _liveTrips = <String>{};

  bool hasLivePosition(String tripId) => _liveTrips.contains(tripId);

  DocumentReference<Map<String, dynamic>> _livePosition(String tripId) =>
      _trip(tripId).collection('vivo').doc('posicion');

  static bool _usesLivePosition(Map<String, dynamic> data) =>
      data['gpsVivo'] == true &&
      SolicitudEstado.isSesionActiva(
        SolicitudEstado.normalize('${data['estado'] ?? ''}'),
      );

  /// Une la solicitud con `vivo/posicion` cuando el viaje la usa. El conductor
  /// con una versión vieja sigue escribiendo en la solicitud: gana la más
  /// reciente.
  ///
  /// El primer viaje espera a esa posición, 2 s como mucho: la de la solicitud
  /// es donde el conductor aceptó, y el mapa abriría ahí.
  Stream<Trip> watch(String tripId) {
    late final StreamController<Trip> controller;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? tripSub,
        liveSub;
    DocumentSnapshot<Map<String, dynamic>>? doc;
    Map<String, dynamic>? live;
    Timer? waiting;
    var ready = false;

    void emit({bool fromServer = false}) {
      final data = doc?.data() ?? const <String, dynamic>{};
      controller.add(
        parse(tripId, _withLivePosition(data, live), fromServer: fromServer),
      );
    }

    void emitTrip() => emit(
      fromServer: !doc!.metadata.isFromCache && !doc!.metadata.hasPendingWrites,
    );

    /// La primera vez entrega lo que esperaba. `false` si ya no esperaba.
    bool release() {
      if (ready) return false;
      ready = true;
      waiting?.cancel();
      emitTrip();
      return true;
    }

    void onTrip(DocumentSnapshot<Map<String, dynamic>> snapshot) {
      doc = snapshot;
      if (_usesLivePosition(snapshot.data() ?? const {})) {
        _liveTrips.add(tripId);
        // Con metadatos: si el teléfono tenía la misma posición guardada, es
        // el único aviso de que el servidor la confirmó.
        liveSub ??= _livePosition(tripId)
            .snapshots(includeMetadataChanges: true)
            .listen(
              (position) {
                final before = live;
                live = position.data();
                if (!ready && position.metadata.isFromCache) return;
                if (release() || live == null) return;
                // Sin hora del servidor: la de la solicitud ya es vieja.
                if (!mapEquals(before, live)) emit();
              },
              // Sin permiso queda la posición de la solicitud; el siguiente
              // cambio del viaje vuelve a intentarlo.
              onError: (Object e, StackTrace st) {
                ErrorReporter.report(e, st, reason: 'live_position');
                liveSub?.cancel();
                liveSub = null;
                release();
              },
            );
        if (!ready) {
          waiting ??= Timer(const Duration(seconds: 2), release);
          return;
        }
      } else {
        _liveTrips.remove(tripId);
      }
      if (release()) return;
      emitTrip();
    }

    controller = StreamController<Trip>(
      onListen: () => tripSub = _trip(tripId).snapshots().listen(
        onTrip,
        // Borrado o ya de otro: las reglas cortan la lectura.
        onError: (Object e) => controller.addError(
          e is FirebaseException && e.code == 'permission-denied'
              ? const TripUnavailableException()
              : e,
        ),
      ),
      onCancel: () async {
        waiting?.cancel();
        await liveSub?.cancel();
        await tripSub?.cancel();
      },
    );
    return controller.stream;
  }

  static Map<String, dynamic> _withLivePosition(
    Map<String, dynamic> data,
    Map<String, dynamic>? live,
  ) {
    if (live == null) return data;
    final driver = _asStringMap(data['conductor']) ?? <String, dynamic>{};
    final livedAt = live['updatedAt'], tripAt = driver['lastUpdated'];
    // `null`: recién escrita en este teléfono.
    if (livedAt is Timestamp &&
        tripAt is Timestamp &&
        livedAt.compareTo(tripAt) < 0) {
      return data;
    }
    final point = {'lat': live['lat'], 'lng': live['lng']};
    return {
      ...data,
      'conductor': {
        ...driver,
        ...point,
        'ubicacion': {...?_asStringMap(driver['ubicacion']), ...point},
      },
    };
  }

  /// `null` si el documento no existe o ya es de otro: las reglas niegan
  /// también la lectura de uno borrado. Sin red lanza.
  Future<Trip?> find(String tripId) async {
    try {
      final data = (await _trip(tripId).get()).data();
      return data == null ? null : parse(tripId, data);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }

  /// Su viaje sin terminar. Ni uno programado ni una búsqueda con "Avísame"
  /// cuentan: esos los muestra el inicio.
  ///
  /// Solo se filtra por `cliente.id` o `conductor.id`: las reglas rechazan la
  /// consulta con cualquier otro campo.
  Future<Trip?> findActive(String userId, {required bool asDriver}) async {
    final trips = await _trips
        .where(asDriver ? 'conductor.id' : 'cliente.id', isEqualTo: userId)
        .limit(20)
        .get();
    for (final doc in trips.docs) {
      final trip = parse(doc.id, doc.data());
      if (SolicitudEstado.isSesionActiva(trip.status) ||
          (trip.status == SolicitudEstado.buscando && !trip.notifyWhenFound)) {
        return trip;
      }
    }
    return null;
  }

  /// Se leen cada tanto y no en vivo: cada viaje cambia con cada posición del
  /// conductor, y cada cambio se cobra como una lectura.
  Future<List<LiveTrip>> findLive() async {
    final found = await _trips
        .where(
          'estado',
          whereIn: const [
            SolicitudEstado.buscando,
            'pending',
            'pendiente',
            SolicitudEstado.asignado,
            SolicitudEstado.enEspera,
            SolicitudEstado.enCamino,
            SolicitudEstado.enRuta,
          ],
        )
        .get(const GetOptions(source: Source.server));
    final positions = await Future.wait([
      for (final doc in found.docs)
        _usesLivePosition(doc.data())
            ? _livePosition(
                doc.id,
              ).get().then((s) => s.data()).catchError((Object _) => null)
            : Future<Map<String, dynamic>?>.value(),
    ]);
    return [
      for (final (i, doc) in found.docs.indexed)
        LiveTrip(
          parse(doc.id, _withLivePosition(doc.data(), positions[i])),
          // El servidor la renueva al activar uno programado.
          requestedAt: (doc.data()['createdAt'] as Timestamp?)?.toDate(),
          offerCount: _pendingOffers(doc.data()['contraofertas']),
        ),
    ];
  }

  static int _pendingOffers(Object? offers) => offers is Map
      ? offers.values
            .where((o) => o is Map && o['estado'] == 'pendiente_cliente')
            .length
      : 0;

  // Las formas en que se ha guardado un viaje completado.
  static const _completedStatuses = ['completado', 'completada', 'finalizado'];

  /// Sin [since] los lee todos y filtra aquí, no en la consulta:
  /// los viajes viejos guardaron el estado de otras formas.
  ///
  /// Con [since] son dos consultas, porque los cancelados en ruta no tienen
  /// `completedAt`. De esos hay muy pocos: se piden todos.
  Stream<TripHistory> watchHistory(
    String userId, {
    required bool asDriver,
    DateTime? since,
  }) {
    final mine = _trips.where(
      asDriver ? 'conductor.id' : 'cliente.id',
      isEqualTo: userId,
    );
    // Para saber cuándo el servidor confirmó lo que salió de la copia.
    if (since == null) {
      return mine
          .snapshots(includeMetadataChanges: true)
          .map(
            (snap) => TripHistory(
              _history(snap.docs),
              isComplete: !snap.metadata.isFromCache,
            ),
          );
    }
    final completed = mine
        .where('estado', whereIn: _completedStatuses)
        .orderBy('completedAt', descending: true)
        .where(
          'completedAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(since),
        );
    return _latestOfBoth(
      completed.snapshots(includeMetadataChanges: true),
      mine
          .where('canceladaEnRuta', isEqualTo: true)
          .snapshots(includeMetadataChanges: true),
    ).map((both) {
      final (done, cancelled) = both;
      return TripHistory(
        _history([
          ...done.docs,
          for (final doc in cancelled.docs)
            if (!(_finishedAt(doc.data())?.isBefore(since) ?? true)) doc,
        ]),
        isComplete:
            !done.metadata.isFromCache && !cancelled.metadata.isFromCache,
      );
    });
  }

  static List<Trip> _history(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) => [for (final doc in docs) parse(doc.id, doc.data())]
    ..removeWhere((t) => !t.isInHistory)
    ..sort((a, b) {
      final first = a.finishedAt, second = b.finishedAt;
      if (first == null || second == null) {
        return first == second ? 0 : (first == null ? 1 : -1);
      }
      return second.compareTo(first);
    });

  /// Lo último de los dos, desde que ambos responden.
  static Stream<(T, T)> _latestOfBoth<T extends Object>(
    Stream<T> first,
    Stream<T> second,
  ) {
    late final StreamController<(T, T)> controller;
    final subscriptions = <StreamSubscription<T>>[];
    T? a, b;
    void emit() {
      if ((a, b) case (final T x, final T y)) controller.add((x, y));
    }

    controller = StreamController(
      onListen: () => subscriptions.addAll([
        first.listen((v) {
          a = v;
          emit();
        }, onError: controller.addError),
        second.listen((v) {
          b = v;
          emit();
        }, onError: controller.addError),
      ]),
      onCancel: () => Future.wait([for (final s in subscriptions) s.cancel()]),
    );
    return controller.stream;
  }

  /// Cuántos viajes completó. Los cuenta el servidor: antes se
  /// descargaban todos solo para saber cuántos eran.
  Future<int> countCompleted(String userId, {required bool asDriver}) async {
    final result = await _trips
        .where(asDriver ? 'conductor.id' : 'cliente.id', isEqualTo: userId)
        .where('estado', whereIn: _completedStatuses)
        .count()
        .get();
    return result.count ?? 0;
  }

  /// Id del último viaje completado que [userId] no ha calificado, o `null`.
  ///
  /// La calificación no existe en el documento hasta que se califica, y
  /// Firestore no puede filtrar por un campo ausente: se miran los 20 más
  /// recientes.
  Future<String?> findUnrated(String userId, {required bool asDriver}) async {
    final completed = _trips
        .where(asDriver ? 'conductor.id' : 'cliente.id', isEqualTo: userId)
        .where('estado', isEqualTo: SolicitudEstado.completado);
    try {
      final latest = await completed
          .orderBy('completedAt', descending: true)
          .limit(asDriver ? 1 : 20)
          .get();
      return latestUnrated(latest.docs, asDriver: asDriver);
    } on FirebaseException catch (e) {
      if (e.code != 'failed-precondition') rethrow;
    }
    // El índice de `firestore.indexes.json` aún no está publicado: sin orden,
    // como antes. Con más de 20 viajes puede no encontrarlo.
    return latestUnrated(
      (await completed.limit(20).get()).docs,
      asDriver: asDriver,
    );
  }

  /// Al conductor solo se le pide la última: hasta hace poco era opcional y
  /// tendría que calificar, una por una, todas las que dejó pasar.
  static String? latestUnrated(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    required bool asDriver,
  }) {
    final sorted = [...docs]
      ..sort((a, b) {
        final first = _finishedAt(a.data());
        final second = _finishedAt(b.data());
        if (first == null || second == null) {
          return first == second ? 0 : (first == null ? 1 : -1);
        }
        return second.compareTo(first);
      });
    for (final doc in asDriver ? sorted.take(1) : sorted) {
      final rating = doc
          .data()[asDriver ? 'calificacionCliente' : 'calificacion'];
      if (rating == null) return doc.id;
    }
    return null;
  }

  /// Los promedios los calcula la Cloud Function `onCalificacionRegistrada`.
  Future<void> rateDriver(String tripId, TripRating rating) =>
      _trip(tripId).update({
        'calificacion': rating.stars,
        'comentarioCalificacion': rating.comment.trim(),
        'fechaCalificacion': FieldValue.serverTimestamp(),
      });

  /// Una sola vez por viaje: las reglas rechazan cambiarla.
  Future<void> rateClient(String tripId, TripRating rating) =>
      _trip(tripId).update({
        'calificacionCliente': rating.stars,
        'comentarioCalificacionCliente': rating.comment.trim(),
        'fechaCalificacionCliente': FieldValue.serverTimestamp(),
      });

  /// Termina el viaje. Lejos del destino guarda además por qué y a cuántos
  /// metros (`motivoTerminacion`, `distanciaDestinoMetros`).
  Future<void> finish(
    String tripId, {
    String? reason,
    double? metersFromDestination,
  }) => setStatus(
    tripId,
    SolicitudEstado.completado,
    extra: {
      'motivoTerminacion': ?reason,
      'distanciaDestinoMetros': ?metersFromDestination?.round(),
    },
  );

  Future<void> setStatus(
    String tripId,
    String status, {
    Map<String, dynamic> extra = const {},
  }) {
    final normalized = SolicitudEstado.normalize(status);
    return _trip(tripId).set({
      'estado': normalized,
      'updatedAt': FieldValue.serverTimestamp(),
      if (normalized == SolicitudEstado.completado) ...{
        'completedAt': FieldValue.serverTimestamp(),
        'fecha de terminacion': FieldValue.serverTimestamp(),
      },
      // Inicio único de la espera: sin él, cada teléfono la contaba desde que
      // vio el estado y el cliente que entraba tarde volvía a ver 3:00
      // completos. Después solo lo mueve [extendWait].
      if (normalized == SolicitudEstado.enEspera)
        'esperaIniciadaEn': FieldValue.serverTimestamp(),
      ...extra,
    }, SetOptions(merge: true));
  }

  /// [waitingSince]: la espera que se acabó. Si entretanto se amplió, el
  /// servidor tiene otra y no se cancela nada.
  ///
  /// En transacción: lo dispara un reloj del teléfono del conductor, y el
  /// cliente puede confirmar "voy en camino" justo en ese momento. Sin releer
  /// el estado, ganaba quien escribiera de último.
  Future<void> markNoResponse(String tripId, {DateTime? waitingSince}) =>
      _db.runTransaction((tx) async {
        final ref = _trip(tripId);
        final data = (await tx.get(ref)).data() ?? const <String, dynamic>{};
        final status = SolicitudEstado.normalize(
          (data['estado'] ?? data['status'] ?? '').toString(),
        );
        if (status != SolicitudEstado.enEspera) return;
        final started = data['esperaIniciadaEn'];
        if (waitingSince != null &&
            started is Timestamp &&
            !started.toDate().isAtSameMomentAs(waitingSince)) {
          return;
        }
        tx.set(ref, {
          'estado': SolicitudEstado.sinRespuesta,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });

  /// La espera vuelve a empezar. Se mueve su inicio en vez de guardar un tiempo
  /// extra: así las versiones viejas de la app también cuentan bien.
  ///
  /// En transacción: el cliente pudo confirmar, o el viaje cancelarse, justo
  /// antes. El cliente solo puede una vez.
  Future<void> extendWait(String tripId, {required bool asClient}) {
    final ref = _trip(tripId);
    return _db.runTransaction((tx) async {
      final data = (await tx.get(ref)).data() ?? const <String, dynamic>{};
      final status = SolicitudEstado.normalize(
        (data['estado'] ?? data['status'] ?? '').toString(),
      );
      if (status != SolicitudEstado.enEspera) return;
      if (asClient && data['esperaAmpliadaPorCliente'] == true) return;
      tx.update(ref, {
        'esperaIniciadaEn': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        if (asClient) 'esperaAmpliadaPorCliente': true,
      });
    });
  }

  /// Las dos claves: cada lector usa una distinta.
  Future<void> setPaymentMethod(String tripId, String method) =>
      _trip(tripId).set({
        'paymentMethod': method,
        'metodoPago': method,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  /// [penaltyNotified]: se le avisó que le costará en el siguiente viaje. Sin
  /// esa marca el servidor no lo cobra.
  Future<void> cancel(
    String tripId, {
    required String by,
    String? reason,
    bool penaltyNotified = false,
  }) => _trip(tripId).set({
    'estado': SolicitudEstado.cancelado,
    'cancelledAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
    if (by.isNotEmpty) 'cancelledBy': by,
    if (reason != null && reason.isNotEmpty) 'cancelReason': reason,
    if (penaltyNotified) 'avisoPenalizacion': true,
  }, SetOptions(merge: true));

  /// Solo `conductor.*`, sin tocar el estado.
  Future<void> updateDriverInfo(
    String tripId,
    Map<String, dynamic> changes,
  ) async {
    if (changes.isEmpty) return;
    await _trip(tripId).update({
      'updatedAt': FieldValue.serverTimestamp(),
      for (final entry in changes.entries)
        'conductor.${entry.key}': entry.value,
    });
  }

  /// Si el cliente la sabe leer, solo a `vivo/posicion`: no reescribe
  /// la solicitud ni dispara sus funciones. Si las reglas aún no lo permiten,
  /// como antes.
  ///
  /// En la solicitud va por duplicado, en `conductor` y en
  /// `conductor.ubicacion`: cada versión de la app lee una distinta.
  Future<void> updateDriverPosition(String tripId, Coordinates position) async {
    if (_liveTrips.contains(tripId)) {
      try {
        return await _livePosition(tripId).set({
          'lat': position.latitude,
          'lng': position.longitude,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } on Exception {
        // Cae a la solicitud: el cliente no puede quedarse sin la posición.
      }
    }
    await _trip(tripId).update({
      'conductor.lat': position.latitude,
      'conductor.lng': position.longitude,
      'conductor.lastUpdated': FieldValue.serverTimestamp(),
      'conductor.ubicacion.lat': position.latitude,
      'conductor.ubicacion.lng': position.longitude,
      'conductor.ubicacion.lastUpdated': FieldValue.serverTimestamp(),
    });
  }

  /// Token de la Live Activity del cliente (iPhone): con él el servidor
  /// (`onLlegadaEnVivo`) la actualiza con la app dormida.
  Future<void> saveLiveActivityToken(String tripId, String token) =>
      _trip(tripId).update({'cliente.liveActivityToken': token});

  // ── Código de recogida ─────────────────────────────────────────────────

  Stream<PickupCode?> watchPickupCode(String tripId) =>
      _trip(tripId).snapshots().map((doc) => parsePickupCode(doc.data()));

  Future<PickupCode?> getPickupCode(String tripId) async =>
      parsePickupCode((await _trip(tripId).get()).data());

  Future<void> savePickupCode(String tripId, String code) =>
      _mergeCode(tripId, {
        'codigo': code,
        'generadoEn': FieldValue.serverTimestamp(),
        'validadoEn': null,
        'intentosFallidos': 0,
      });

  Future<void> markPickupCodeValidated(String tripId) =>
      _mergeCode(tripId, {'validadoEn': FieldValue.serverTimestamp()});

  /// Solo se anota, para revisarlo después: no bloquea tras varios intentos.
  Future<void> countFailedAttempt(String tripId) =>
      _mergeCode(tripId, {'intentosFallidos': FieldValue.increment(1)});

  Future<void> _mergeCode(String tripId, Map<String, dynamic> code) =>
      _trip(tripId).set({'verificacion': code}, SetOptions(merge: true));

  static PickupCode? parsePickupCode(Map<String, dynamic>? data) {
    final code = _asStringMap(data?['verificacion']);
    final digits = (code?['codigo'] ?? '').toString();
    if (digits.isEmpty) return null;
    return PickupCode(
      code: digits,
      validated: code?['validadoEn'] is Timestamp,
    );
  }

  // ── Lectura, con las mismas variantes de claves que acepta la app ──────

  static Trip parse(
    String id,
    Map<String, dynamic> data, {
    bool fromServer = false,
  }) {
    final updatedTs = data['updatedAt'];
    final waitingTs = data['esperaIniciadaEn'];
    final destination = _asStringMap(data['destino']);
    final fare = _asStringMap(data['tarifa']);

    return Trip(
      id: id,
      status: SolicitudEstado.normalize(
        (data['estado'] ?? data['status'] ?? '').toString(),
      ),
      client: _party(_asStringMap(data['cliente'])),
      driver: _party(_asStringMap(data['conductor'])),
      destinationAddress: _firstText([
        data['destinoDireccion'],
        destination?['direccion'],
        destination?['title'],
        destination?['address'],
        if (data['destino'] case final String text) text,
      ]),
      destination: switch (data['destino']) {
        final GeoPoint point => Coordinates(point.latitude, point.longitude),
        _ => _position(destination),
      },
      waitingSince: waitingTs is Timestamp ? waitingTs.toDate() : null,
      clientExtendedWait: data['esperaAmpliadaPorCliente'] == true,
      notifyWhenFound: data['avisarAlEncontrar'] == true,
      serverTime: fromServer && updatedTs is Timestamp
          ? updatedTs.toDate()
          : null,
      fare:
          _double(
            fare?['total'] ??
                data['valorServicio'] ??
                data['valor'] ??
                data['tarifaTotal'] ??
                data['precio'],
          ) ??
          0,
      fareAdjustment:
          _double(_asStringMap(data['ajustePenalizacion'])?['valor']) ?? 0,
      paymentMethod:
          (data['paymentMethod'] ??
                  data['metodoPago'] ??
                  data['metodo_pago'] ??
                  '')
              .toString(),
      isMoto:
          (data['tipoVehiculo'] ?? data['tipo_vehiculo'] ?? '')
              .toString()
              .trim()
              .toLowerCase() ==
          'moto',
      finishedAt: _finishedAt(data),
      cancelledOnRoute: data['canceladaEnRuta'] == true,
      ratingByClient: _rating(
        data['calificacion'] ??
            data['calificacion_cliente'] ??
            data['rating'] ??
            data['calificacion cliente'],
        data['comentarioCalificacion'],
        data['fechaCalificacion'],
      ),
      ratingByDriver: _rating(
        data['calificacionCliente'],
        data['comentarioCalificacionCliente'],
        data['fechaCalificacionCliente'],
      ),
    );
  }

  static DateTime? _finishedAt(Map<String, dynamic> data) {
    final value =
        data['completedAt'] ??
        data['fecha de terminacion'] ??
        data['cancelledAt'];
    return value is Timestamp ? value.toDate() : null;
  }

  /// [raw]: las estrellas o, en viajes viejos, un mapa con todo.
  static TripRating? _rating(dynamic raw, dynamic comment, dynamic date) {
    final old = _asStringMap(raw);
    final stars =
        _double(
          old == null
              ? raw
              : old['score'] ??
                    old['puntaje'] ??
                    old['valor'] ??
                    old['estrellas'] ??
                    old['rating'] ??
                    old['value'],
        ) ??
        0;
    final text = _firstText([
      for (final value in [comment, old?['comentarioCalificacion']])
        if (value != 'null') value,
    ]);
    if (stars <= 0 && text.isEmpty) return null;
    final when =
        old?['fecha'] ??
        old?['fechaCalificacion'] ??
        old?['createdAt'] ??
        old?['timestamp'] ??
        date;
    return TripRating(
      stars.clamp(0, 5).toDouble(),
      text,
      when is Timestamp ? when.toDate() : null,
    );
  }

  static TripParty _party(Map<String, dynamic>? data) {
    if (data == null) return const TripParty();
    final place = _asStringMap(data['ubicacion']);

    // Cada coordenada por separado: puede venir una en el submapa y la otra
    // suelta.
    final lat =
        _double(place?['lat'] ?? place?['latitude']) ??
        _double(data['lat'] ?? data['latitude']);
    final lng =
        _double(place?['lng'] ?? place?['longitude'] ?? place?['longitud']) ??
        _double(data['lng'] ?? data['longitude'] ?? data['longitud']);

    return TripParty(
      id: (data['id'] ?? data['uid'] ?? data['conductorId'] ?? '').toString(),
      name: (data['nombre'] ?? data['name'] ?? '').toString(),
      photoUrl:
          (data['foto'] ??
                  data['photo'] ??
                  data['photoUrl'] ??
                  data['imagen'] ??
                  '')
              .toString(),
      vehiclePhotoUrl:
          (data['fotoVehiculo'] ??
                  data['foto_carro'] ??
                  data['vehiclePhotoUrl'] ??
                  data['fotoAuto'] ??
                  '')
              .toString(),
      plate:
          (data['placa'] ??
                  data['placaVehiculo'] ??
                  data['vehiclePlate'] ??
                  data['placa_auto'] ??
                  '')
              .toString(),
      vehicleModel: (data['modeloVehiculo'] ?? '').toString(),
      vehicleColor: (data['colorVehiculo'] ?? '').toString(),
      payments: PaymentAccounts.fromMap(data['pagos']),
      rating:
          _double(
            data['calificacionPromedio'] ??
                data['calificacion'] ??
                data['rating'],
          ) ??
          0,
      ratingCount:
          _double(
            data['totalCalificaciones'] ??
                data['totalRatings'] ??
                data['ratingCount'],
          )?.toInt() ??
          0,
      address: _firstText([
        place?['direccion'],
        place?['address'],
        place?['texto'],
        place?['title'],
        place?['address_text'],
        place?['formatted_address'],
        place?['descripcion'],
        data['direccion'],
        data['origenTitle'],
        data['address'],
        data['direccion_recoger'],
        data['direccion_origen'],
      ]),
      position: lat != null && lng != null ? Coordinates(lat, lng) : null,
    );
  }

  static Coordinates? _position(Map<String, dynamic>? map) {
    final lat = _double(map?['lat'] ?? map?['latitude']);
    final lng = _double(map?['lng'] ?? map?['longitude'] ?? map?['longitud']);
    return lat != null && lng != null ? Coordinates(lat, lng) : null;
  }

  static String _firstText(Iterable<dynamic> candidates) {
    for (final raw in candidates) {
      final text = raw?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  static Map<String, dynamic>? _asStringMap(dynamic value) => value is Map
      ? value.map((key, val) => MapEntry(key.toString(), val))
      : null;

  static double? _double(dynamic value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');
}
