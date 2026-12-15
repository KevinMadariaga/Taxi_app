import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/casos_uso/calcular_tarifa_base_usecase.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/validar_valor_servicio.dart'
    as fare_rules;
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/penalty/penalty_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_stop.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// "Detalle de la solicitud": ruta entre recogida y destino, precio,
/// vehículo, pago y nota; [create] pide el viaje.
class ConfirmTripViewModel extends ChangeNotifier {
  ConfirmTripViewModel({
    required LocationModel origin,
    required LocationModel destination,
    required LocationRepository location,
    required RouteRepository routes,
    required TripRequestRepository trips,
    required PenaltyRepository penalties,
    required String? clientId,
    VehicleType vehicle = VehicleType.carro,
    this.vehicleChosen = false,
    CalcularTarifaBaseUseCase baseFare = const CalcularTarifaBaseUseCase(),
  }) : _origin = origin,
       _destination = destination,
       _location = location,
       _routes = routes,
       _trips = trips,
       _vehicle = vehicle,
       _baseFare = baseFare {
    _fare = _baseFare(vehicle);
    create = Command0(_create)..addListener(_notify);
    if (clientId != null) {
      _penaltySub = penalties.watchPending(clientId, asDriver: false).listen((
        pending,
      ) {
        _owesPenalty = pending;
        _notify();
      });
    }
  }

  final LocationRepository _location;
  final RouteRepository _routes;
  final TripRequestRepository _trips;
  final CalcularTarifaBaseUseCase _baseFare;

  /// Tras este tiempo en segundo plano la ruta y la tarifa (día/noche)
  /// pueden haber cambiado: se recargan al volver.
  static const resumeReloadThreshold = Duration(seconds: 12);

  /// El vehículo ya se eligió antes de llegar ("Elige tu vehículo"): al
  /// buscar conductor no se vuelve a preguntar.
  final bool vehicleChosen;

  /// Pide el viaje con lo elegido en pantalla.
  late final Command0<CreateTripOutcome> create;

  LocationModel _origin;
  LocationModel _destination;
  VehicleType _vehicle;
  late String _fare;
  String _paymentMethod = 'Efectivo';
  String _comment = '';
  String? _originAddress;
  bool _resolvingOriginAddress = false;
  Set<Polyline> _polylines = {};
  bool _loadingRoute = false;
  double? _routeDistanceKm;

  // Descarta rutas que llegan tarde si recogida o destino cambiaron antes.
  int _routeToken = 0;
  bool _disposed = false;
  StreamSubscription<bool>? _penaltySub;
  bool _owesPenalty = false;

  LocationModel get origin => _origin;
  LocationModel get destination => _destination;
  VehicleType get vehicle => _vehicle;
  String get fare => _fare;

  /// Este viaje le costará más por haber cancelado uno en curso.
  bool get owesPenalty => _owesPenalty;
  String get paymentMethod => _paymentMethod;
  String get comment => _comment;

  /// Dirección de la recogida; `null` mientras se busca la primera vez.
  String? get originAddress => _originAddress;
  bool get resolvingOriginAddress => _resolvingOriginAddress;
  Set<Polyline> get polylines => _polylines;
  bool get isLoadingRoute => _loadingRoute;
  double? get routeDistanceKm => _routeDistanceKm;
  bool get isSubmitting => create.running;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Precio sugerido para [type] con la distancia de la ruta actual.
  String fareFor(VehicleType type) =>
      _baseFare(type, distanciaKm: _routeDistanceKm);

  /// Recuadro con recogida y destino, para encuadrar el mapa.
  LatLngBounds get bounds {
    final a = _origin.position;
    final b = _destination.position;
    return LatLngBounds(
      southwest: LatLng(
        math.min(a.latitude, b.latitude),
        math.min(a.longitude, b.longitude),
      ),
      northeast: LatLng(
        math.max(a.latitude, b.latitude),
        math.max(a.longitude, b.longitude),
      ),
    );
  }

  bool shouldReloadOnResume(DateTime pausedAt, DateTime now) =>
      now.difference(pausedAt) >= resumeReloadThreshold;

  /// Dirección de la recogida y ruta. También al volver de segundo plano:
  /// la tarifa cambia entre día y noche.
  Future<void> load() async {
    _fare = fareFor(_vehicle);
    await Future.wait([_loadOriginAddress(), _traceRoute()]);
  }

  Future<void> _loadOriginAddress() async {
    final known = _origin.subtitle?.trim() ?? '';
    if (known.isNotEmpty) {
      _originAddress = known;
      _notify();
      return;
    }
    _resolvingOriginAddress = true;
    _notify();
    _originAddress = await _location.addressFor(_coords(_origin.position));
    _resolvingOriginAddress = false;
    _notify();
  }

  /// Cambia la recogida. Sin [address] se busca la del punto.
  Future<void> setOrigin(LatLng position, {String? address}) async {
    final text = await _addressOr(address, position);
    _origin = LocationModel(position: position, title: text, subtitle: text);
    _originAddress = text;
    _notify();
    unawaited(_traceRoute());
  }

  /// Cambia el destino. Sin [address] se busca la del punto.
  Future<void> setDestination(LatLng position, {String? address}) async {
    final text = await _addressOr(address, position);
    _destination = LocationModel(
      position: position,
      title: text,
      subtitle: text,
    );
    _notify();
    unawaited(_traceRoute());
  }

  Future<String> _addressOr(String? address, LatLng position) async {
    final text = address?.trim() ?? '';
    return text.isNotEmpty ? text : _location.addressFor(_coords(position));
  }

  static Coordinates _coords(LatLng p) => Coordinates(p.latitude, p.longitude);

  Future<void> _traceRoute() async {
    final token = ++_routeToken;
    _loadingRoute = true;
    _notify();
    final result = await _routes.trace(
      _coords(_origin.position),
      _coords(_destination.position),
    );
    if (token != _routeToken) return;
    _loadingRoute = false;
    // El repositorio siempre trae un trazado; si aun así falla, el mapa
    // queda con los dos marcadores y la tarifa base.
    if (result case Ok(:final value)) {
      _polylines = {
        Polyline(
          polylineId: const PolylineId('route'),
          points: [
            for (final p in value.points) LatLng(p.latitude, p.longitude),
          ],
          color: AppColores.primary,
          width: 5,
          geodesic: true,
        ),
      };
      _routeDistanceKm = value.distanceKm;
      _fare = fareFor(_vehicle);
    }
    _notify();
  }

  void setVehicle(VehicleType type) {
    if (_vehicle == type) return;
    _vehicle = type;
    _fare = fareFor(type);
    _notify();
  }

  void setPaymentMethod(String value) {
    if (_paymentMethod == value) return;
    _paymentMethod = value;
    _notify();
  }

  void setComment(String value) {
    final next = value.trim();
    if (_comment == next) return;
    _comment = next;
    _notify();
  }

  /// Mínimo aceptable según la hora. [type] permite validar en el selector
  /// antes de confirmar el cambio de vehículo.
  int minFare({VehicleType? type}) =>
      fare_rules.valorMinimoPermitido(type ?? _vehicle);

  /// Techo contra errores de digitación: 20× el sugerido para la ruta.
  int maxFare({VehicleType? type}) => fare_rules.valorMaximoPermitido(
    type ?? _vehicle,
    distanciaKm: _routeDistanceKm,
  );

  /// `null` si [digits] es aceptable; si no, el motivo para mostrar.
  String? validateFare(String digits, {VehicleType? type}) =>
      fare_rules.validarValorServicio(
        digits,
        tipo: type ?? _vehicle,
        distanciaKm: _routeDistanceKm,
      );

  void setFare(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    final normalized = int.tryParse(digits)?.toString();
    if (normalized == null || _fare == normalized) return;
    _fare = normalized;
    _notify();
  }

  static TripStop _stop(LocationModel l) => TripStop(
    position: _coords(l.position),
    name: l.title ?? '',
    address: l.subtitle ?? '',
  );

  Future<Result<CreateTripOutcome>> _create() => _trips.create(
    TripDraft(
      origin: _stop(_origin),
      destination: _stop(_destination),
      vehicle: _vehicle,
      paymentMethod: _paymentMethod,
      comment: _comment,
      fare: _fare,
    ),
  );

  @override
  void dispose() {
    _disposed = true;
    unawaited(_penaltySub?.cancel());
    // El Command no se dispone: si la vista se cierra mientras corre, su
    // último aviso reventaría.
    create.removeListener(_notify);
    super.dispose();
  }
}
