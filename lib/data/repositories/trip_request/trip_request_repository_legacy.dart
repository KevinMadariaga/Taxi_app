import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/confirmar_solicitud/datos/repositorios/cliente_repository_impl.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/datos/repositorios/solicitud_repository_impl.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/casos_uso/crear_solicitud_usecase.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/entidades/solicitud_borrador.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/modelos/crear_solicitud_resultado.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_stop.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'trip_request_repository.dart';

// ponytail: delega en `CrearSolicitudUseCase` (legacy): así el documento de
// `solicitudes` se escribe exactamente igual. Se reemplaza al migrar
// "Solicitud de viaje".
class TripRequestRepositoryLegacy implements TripRequestRepository {
  TripRequestRepositoryLegacy({CrearSolicitudUseCase? legacy})
    : _legacy =
          legacy ??
          CrearSolicitudUseCase(
            solicitudRepository: SolicitudRepositoryImpl(),
            clienteRepository: ClienteRepositoryImpl(),
          );

  final CrearSolicitudUseCase _legacy;

  static LocationModel _toLegacy(TripStop stop) => LocationModel(
    position: LatLng(stop.position.latitude, stop.position.longitude),
    title: stop.name,
    subtitle: stop.address,
  );

  @override
  Future<Result<CreateTripOutcome>> create(TripDraft draft) async {
    try {
      final result = await _legacy(
        SolicitudBorrador(
          origen: _toLegacy(draft.origin),
          destino: _toLegacy(draft.destination),
          tipoVehiculo: draft.vehicle,
          metodoPago: draft.paymentMethod,
          comentario: draft.comment,
          valorServicio: draft.fare,
          programadaPara: draft.scheduledFor,
        ),
      );
      return switch (result) {
        SolicitudCreada(:final solicitudId) => Result.ok(
          TripCreated(solicitudId),
        ),
        SolicitudActivaExistente(:final solicitudId) => Result.ok(
          TripAlreadyActive(solicitudId),
        ),
        CrearSolicitudFallo(:final motivo) => Result.error(
          AppException(motivo),
        ),
      };
    } on Exception catch (e) {
      return Result.error(e);
    } catch (e) {
      return Result.error(Exception(e.toString()));
    }
  }
}
