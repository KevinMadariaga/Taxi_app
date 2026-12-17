import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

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

  final List<Uri> links = [];

  @override
  Future<bool> openLink(Uri link) async {
    links.add(link);
    return succeed;
  }

  final List<String> dialed = [];

  @override
  Future<bool> dial(String number) async {
    dialed.add(number);
    return succeed;
  }

  final List<Coordinates> navigations = [];

  @override
  Future<bool> openNavigation(Coordinates destination) async {
    navigations.add(destination);
    return succeed;
  }
}
