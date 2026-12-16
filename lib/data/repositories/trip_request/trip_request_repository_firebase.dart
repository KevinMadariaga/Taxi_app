import 'dart:async';

import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/confirmar_solicitud/datos/repositorios/cliente_repository_impl.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/datos/repositorios/solicitud_repository_impl.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/casos_uso/crear_solicitud_usecase.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/entidades/solicitud_borrador.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/modelos/crear_solicitud_resultado.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/trip_request/driver_request_firestore_service.dart';
import 'package:taxi_app/data/services/trip_request/trip_request_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/domain/models/trip_stop.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'trip_request_repository.dart';

class TripRequestRepositoryFirebase implements TripRequestRepository {
  TripRequestRepositoryFirebase({
    TripRequestFirestoreService? service,
    DriverRequestFirestoreService? driverService,
    CrearSolicitudUseCase? legacyCreate,
  }) : _service = service ?? TripRequestFirestoreService(),
       _driverService = driverService,
       _legacyCreate =
           legacyCreate ??
           CrearSolicitudUseCase(
             solicitudRepository: SolicitudRepositoryImpl(),
             clienteRepository: ClienteRepositoryImpl(),
           );

  final TripRequestFirestoreService _service;
  DriverRequestFirestoreService? _driverService;

  // Perezoso: los tests del cliente no necesitan armarlo.
  DriverRequestFirestoreService get _driver =>
      _driverService ??= DriverRequestFirestoreService();

  // ponytail: crear sigue en `CrearSolicitudUseCase` (legacy) para escribir el
  // documento exactamente igual; pasa al service al migrar su lógica.
  final CrearSolicitudUseCase _legacyCreate;

  static const _genericError = AppException(
    'No se pudo completar. Revisa tu conexión e intenta de nuevo.',
  );

  Future<Result<T>> _run<T>(String reason, Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on AppException catch (e) {
      return Result.error(e);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'trip_request: $reason');
      return const Result.error(_genericError);
    }
  }

  static LocationModel _toLegacy(TripStop stop) => LocationModel(
    position: LatLng(stop.position.latitude, stop.position.longitude),
    title: stop.name,
    subtitle: stop.address,
  );

  @override
  Future<Result<CreateTripOutcome>> create(TripDraft draft) async {
    final result = await _run(
      'crear',
      () => _legacyCreate(
        SolicitudBorrador(
          origen: _toLegacy(draft.origin),
          destino: _toLegacy(draft.destination),
          tipoVehiculo: draft.vehicle,
          metodoPago: draft.paymentMethod,
          comentario: draft.comment,
          valorServicio: draft.fare,
          programadaPara: draft.scheduledFor,
        ),
      ),
    );
    return switch (result) {
      Ok(value: SolicitudCreada(:final solicitudId)) => Result.ok(
        TripCreated(solicitudId),
      ),
      Ok(value: SolicitudActivaExistente(:final solicitudId)) => Result.ok(
        TripAlreadyActive(solicitudId),
      ),
      Ok(value: CrearSolicitudFallo(:final motivo)) => Result.error(
        AppException(motivo),
      ),
      Error(:final error) => Result.error(error),
    };
  }

  @override
  Stream<TripSearch?> watch(String requestId) => _service.watch(requestId);

  @override
  Future<Result<void>> changeVehicle(String requestId, VehicleType vehicle) =>
      _run('vehiculo', () => _service.setVehicle(requestId, vehicle));

  @override
  Future<Result<void>> changeFare(String requestId, double fare) =>
      _run('valor', () => _service.changeFare(requestId, fare));

  @override
  Future<Result<void>> acceptOffer(String requestId, String driverId) =>
      _run('aceptar', () => _service.acceptOffer(requestId, driverId));

  @override
  Future<Result<void>> rejectOffer(String requestId, String driverId) =>
      _run('rechazar', () => _service.rejectOffer(requestId, driverId));

  @override
  Future<Result<void>> cancel(String requestId) =>
      _run('cancelar', () => _service.cancel(requestId));

  @override
  Future<Result<String?>> cancelForInactivity(String requestId) =>
      _run('inactividad', () => _service.cancelForInactivity(requestId));

  @override
  Future<Result<void>> enableNotify(String requestId) =>
      _run('aviso', () => _service.enableNotify(requestId));

  @override
  Stream<List<PendingTrip>> watchPending(String clientId) =>
      _service.watchPending(clientId).handleError((Object e, StackTrace st) {
        ErrorReporter.report(e, st, reason: 'trip_request: pendientes');
      });

  @override
  Future<Result<void>> cancelPending(String requestId) =>
      _run('cancelar pendiente', () => _service.cancelPending(requestId));

  @override
  Stream<List<OpenTripRequest>> watchOpen(String driverId) =>
      _driver.watchOpen(driverId);

  @override
  Stream<String?> watchAssigned(String driverId) =>
      _driver.watchAssigned(driverId);

  @override
  Stream<RequestAvailability> watchAvailability(
    String requestId,
    String driverId,
  ) => _driver
      .watchAvailability(requestId, driverId)
      .transform(
        StreamTransformer.fromHandlers(
          handleError: (e, st, sink) {
            ErrorReporter.report(e, st, reason: 'trip_request: disponibilidad');
            sink.add(RequestAvailability.unavailable);
            sink.close();
          },
        ),
      );

  @override
  Future<Result<void>> acceptAsDriver(
    String requestId, {
    required DriverProfile driver,
    Coordinates? position,
  }) => _run(
    'conductor acepta',
    () => _driver.accept(requestId, driver: driver, position: position),
  );

  @override
  Future<Result<void>> sendCounteroffer(
    String requestId, {
    required double fare,
    required DriverProfile driver,
    Coordinates? position,
  }) => _run(
    'contraoferta',
    () => _driver.sendCounteroffer(
      requestId,
      fare: fare,
      driver: driver,
      position: position,
    ),
  );

  @override
  Future<void> markSeen(String requestId) =>
      _run('visto', () => _driver.markSeen(requestId));

  @override
  Future<Result<({double average, int count})>> driverRatingFromTrips(
    String driverId,
  ) => _run('calificacion', () => _driver.ratingFromTrips(driverId));
}
