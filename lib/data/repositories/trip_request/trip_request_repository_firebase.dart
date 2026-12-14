import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/confirmar_solicitud/datos/repositorios/cliente_repository_impl.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/datos/repositorios/solicitud_repository_impl.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/casos_uso/crear_solicitud_usecase.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/entidades/solicitud_borrador.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/modelos/crear_solicitud_resultado.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/trip_request/trip_request_firestore_service.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/domain/models/trip_stop.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'trip_request_repository.dart';

class TripRequestRepositoryFirebase implements TripRequestRepository {
  TripRequestRepositoryFirebase({
    TripRequestFirestoreService? service,
    CrearSolicitudUseCase? legacyCreate,
  }) : _service = service ?? TripRequestFirestoreService(),
       _legacyCreate =
           legacyCreate ??
           CrearSolicitudUseCase(
             solicitudRepository: SolicitudRepositoryImpl(),
             clienteRepository: ClienteRepositoryImpl(),
           );

  final TripRequestFirestoreService _service;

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
}
