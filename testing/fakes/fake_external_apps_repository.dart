import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';

/// [ExternalAppsRepository] que registra lo que se intentó abrir.
class FakeExternalAppsRepository implements ExternalAppsRepository {
  bool succeed = true;
  final List<({String phone, String message})> opened = [];

  @override
  Future<bool> openWhatsApp({
    required String phone,
    required String message,
  }) async {
    opened.add((phone: phone, message: message));
    return succeed;
  }
}
