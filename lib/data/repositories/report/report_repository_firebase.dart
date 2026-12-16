import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/report/report_firestore_service.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'report_repository.dart';

class ReportRepositoryFirebase implements ReportRepository {
  ReportRepositoryFirebase({required ReportFirestoreService service})
    : _service = service;

  final ReportFirestoreService _service;

  @override
  Future<Result<void>> reportDriver({
    required String tripId,
    required String clientId,
    required String driverName,
    required List<String> reasons,
    required String comment,
  }) async {
    try {
      await _service.reportDriver(
        tripId: tripId,
        clientId: clientId,
        driverName: driverName,
        reasons: reasons,
        comment: comment,
      );
      return const Result.ok(null);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'reporte del conductor');
      return const Result.error(
        AppException(
          'No se pudo enviar el reporte. Revisa tu conexión e intenta de '
          'nuevo.',
        ),
      );
    }
  }

  @override
  Future<Result<int>> countAbout(String driverName) async {
    try {
      return Result.ok(await _service.countAbout(driverName));
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'reportes de un conductor');
      return const Result.error(AppException('Revisa tu conexión.'));
    }
  }
}
