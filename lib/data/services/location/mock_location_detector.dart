import 'package:geolocator/geolocator.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';

/// Se registra en Crashlytics cuando el GPS del conductor viene de una app de
/// ubicación falsa.
class MockLocationDetected implements Exception {
  const MockLocationDetected(this.origin);

  /// Dónde se detectó: tracking del viaje, lectura puntual, etc.
  final String origin;

  // Mismo texto de siempre: así se agrupa en Crashlytics.
  @override
  String toString() => 'UbicacionSimuladaDetectada(origen: $origin)';
}

/// Detección de ubicación simulada. Decisión de producto: **solo se registra
/// en Crashlytics**; la ubicación se sigue usando igual.
///
/// `Position.isMocked` lo informa Android; en iOS casi siempre es `false`.
///
/// Un reporte por origen y por sesión de la app: con el GPS falso activo llega
/// una posición simulada cada pocos segundos.
class MockLocationDetector {
  MockLocationDetector({
    void Function(Object error, StackTrace stackTrace, {String? reason})?
    report,
  }) : _report = report ?? ErrorReporter.report;

  static final MockLocationDetector instance = MockLocationDetector();

  final void Function(Object error, StackTrace stackTrace, {String? reason})
  _report;
  final _reported = <String>{};

  void check(Position position, {required String origin}) {
    if (!position.isMocked || !_reported.add(origin)) return;
    _report(
      MockLocationDetected(origin),
      StackTrace.current,
      reason: 'Ubicación simulada (mock/GPS falso) detectada en $origin',
    );
  }
}
