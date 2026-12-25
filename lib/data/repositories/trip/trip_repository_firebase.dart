import 'dart:math';

import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'trip_repository.dart';

class TripRepositoryFirebase implements TripRepository {
  TripRepositoryFirebase({
    required TripFirestoreService service,
    Random? random,
  }) : _service = service,
       _random = random ?? Random();

  final TripFirestoreService _service;
  final Random _random;

  Future<Result<T>> _run<T>(String reason, Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'trip: $reason');
      return const Result.error(
        AppException('Revisa tu conexión e intenta de nuevo.'),
      );
    }
  }

  @override
  Stream<Trip> watch(String tripId) => _service.watch(tripId);

  @override
  Future<Result<Trip?>> find(String tripId) =>
      _run('leer', () => _service.find(tripId));

  @override
  Future<Result<Trip?>> findActive(String userId, {required bool asDriver}) =>
      _run('en curso', () => _service.findActive(userId, asDriver: asDriver));

  @override
  Future<Result<List<LiveTrip>>> findLive() =>
      _run('en vivo', _service.findLive);

  @override
  Stream<TripHistory> watchHistory(String userId, {required bool asDriver}) =>
      _service.watchHistory(userId, asDriver: asDriver);

  @override
  Stream<PickupCode?> watchPickupCode(String tripId) =>
      _service.watchPickupCode(tripId);

  @override
  Future<Result<void>> updateDriver(
    String tripId, {
    required DriverProfile before,
    required DriverProfile after,
  }) async {
    final changes = <String, dynamic>{};
    void compare(String key, String? old, String? current) {
      if ((current ?? '').isNotEmpty && current != old) changes[key] = current;
    }

    compare('nombre', before.name, after.name);
    // La foto no: el cliente ve la aprobada (spec 002 RF-28) y, desde la
    // comisión, las reglas rechazan cambiarla y con ella todo lo demás.
    compare('placa', before.plate, after.plate);
    compare('fotoVehiculo', before.vehiclePhotoUrl, after.vehiclePhotoUrl);
    compare('modeloVehiculo', before.vehicleModel, after.vehicleModel);
    compare('colorVehiculo', before.vehicleColor, after.vehicleColor);
    if (changes.isEmpty) return const Result.ok(null);
    return _run(
      'datos del conductor',
      () => _service.updateDriverInfo(tripId, changes),
    );
  }

  @override
  Future<Result<void>> confirmOnMyWay(String tripId) => _run(
    'voy en camino',
    () => _service.setStatus(tripId, SolicitudEstado.enCamino),
  );

  @override
  Future<Result<void>> cancelAsClient(
    String tripId, {
    String? reason,
    bool penaltyNotified = false,
  }) => _run(
    'cancelar cliente',
    () => _service.cancel(
      tripId,
      by: 'cliente',
      reason: reason,
      penaltyNotified: penaltyNotified,
    ),
  );

  /// El código va ANTES que el estado: son dos escrituras sueltas, y con el
  /// orden inverso un fallo dejaba el viaje en `en espera` sin código y sin
  /// botón para reintentar. Al revés solo sobra un código, que se reutiliza.
  @override
  Future<Result<void>> reportArrival(String tripId) =>
      _run('llegada', () async {
        if (await _service.getPickupCode(tripId) == null) {
          await _service.savePickupCode(
            tripId,
            '${1000 + _random.nextInt(9000)}',
          );
        }
        await _service.setStatus(tripId, SolicitudEstado.enEspera);
      });

  @override
  Future<Result<PickupCodeResult>> startRide(String tripId, String code) =>
      _run('validar código', () async {
        final expected = await _service.getPickupCode(tripId);
        if (expected == null) return PickupCodeResult.notGenerated;
        if (expected.code.trim() != code.trim()) {
          await _service.countFailedAttempt(tripId);
          return PickupCodeResult.incorrect;
        }
        await _service.markPickupCodeValidated(tripId);
        await _service.setStatus(tripId, SolicitudEstado.enRuta);
        return PickupCodeResult.correct;
      });

  @override
  Future<Result<void>> finish(
    String tripId, {
    String? reason,
    double? metersFromDestination,
  }) => _run(
    'terminar',
    () => _service.finish(
      tripId,
      reason: reason,
      metersFromDestination: metersFromDestination,
    ),
  );

  @override
  Future<Result<void>> markNoResponse(
    String tripId, {
    DateTime? waitingSince,
  }) => _run(
    'sin respuesta',
    () => _service.markNoResponse(tripId, waitingSince: waitingSince),
  );

  @override
  Future<Result<void>> extendWait(String tripId, {required bool asClient}) =>
      _run('más tiempo', () => _service.extendWait(tripId, asClient: asClient));

  @override
  Future<Result<void>> setPaymentMethod(String tripId, String method) =>
      _run('método de pago', () => _service.setPaymentMethod(tripId, method));

  @override
  Future<Result<int>> countCompleted(String userId, {required bool asDriver}) =>
      _run(
        'contar viajes',
        () => _service.countCompleted(userId, asDriver: asDriver),
      );

  @override
  Future<Result<String?>> findUnrated(
    String userId, {
    required bool asDriver,
  }) => _run(
    'sin calificar',
    () => _service.findUnrated(userId, asDriver: asDriver),
  );

  /// Sin red, Firestore guarda la calificación en el teléfono y la envía
  /// después, pero no responde hasta entonces: se da por hecha en vez de
  /// dejar a la persona esperando.
  @override
  Future<Result<void>> rate(
    String tripId,
    TripRating rating, {
    required bool asDriver,
  }) => _run(
    'calificar',
    () =>
        (asDriver
                ? _service.rateClient(tripId, rating)
                : _service.rateDriver(tripId, rating))
            .timeout(const Duration(seconds: 8), onTimeout: () {}),
  );

  /// `conductor` lo lee la Cloud Function para avisar al cliente y contar la
  /// cancelación en la pausa del conductor.
  @override
  Future<Result<void>> cancelAsDriver(
    String tripId, {
    required String reason,
    bool penaltyNotified = false,
  }) => _run(
    'cancelar conductor',
    () => _service.cancel(
      tripId,
      by: 'conductor',
      reason: reason,
      penaltyNotified: penaltyNotified,
    ),
  );
}
