import 'package:taxi_app/utils/result.dart';

/// Reportes que revisa el administrador.
abstract class ReportRepository {
  /// El error trae un mensaje para mostrar.
  Future<Result<void>> reportDriver({
    required String tripId,
    required String clientId,
    required String driverName,
    required List<String> reasons,
    required String comment,
  });
}
