import 'package:taxi_app/data/repositories/report/report_repository.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

class FakeReportRepository implements ReportRepository {
  bool fail = false;
  final reports = <({List<String> reasons, String comment})>[];

  @override
  Future<Result<void>> reportDriver({
    required String tripId,
    required String clientId,
    required String driverName,
    required List<String> reasons,
    required String comment,
  }) async {
    if (fail) return const Result.error(AppException('Revisa tu conexión.'));
    reports.add((reasons: reasons, comment: comment));
    return const Result.ok(null);
  }

  int about = 0;

  @override
  Future<Result<int>> countAbout(String driverName) async => Result.ok(about);
}
