import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/utils/result.dart';

/// Últimos destinos del cliente con sesión iniciada.
abstract class RecentPlacesRepository {
  /// Más recientes primero.
  Future<Result<List<RecentPlace>>> getRecent();

  /// Lo pone primero; si ya estaba (misma posición) no se duplica.
  Future<Result<void>> add(RecentPlace place);
}
