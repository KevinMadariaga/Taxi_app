import 'package:taxi_app/domain/models/app_update.dart';

abstract class AppUpdateRepository {
  /// La versión nueva, o `null` si no hay o no se pudo saber: no bloquea a
  /// nadie por un fallo de red.
  Future<AppUpdate?> check();

  /// `false` si no se pudo abrir la tienda.
  Future<bool> openStore(AppUpdate update);
}
