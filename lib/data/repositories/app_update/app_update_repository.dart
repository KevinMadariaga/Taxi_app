import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/utils/result.dart';

abstract class AppUpdateRepository {
  /// `Ok` con la versión nueva, o con `null` si no hay. `Error` si no se pudo
  /// saber (sin red o la tienda no respondió): no bloquea a nadie, pero se
  /// puede volver a revisar pronto. Una obligatoria sale aunque la tienda no
  /// responda.
  Future<Result<AppUpdate?>> check();

  /// `false` si no se pudo abrir la tienda.
  Future<bool> openStore(AppUpdate update);
}
