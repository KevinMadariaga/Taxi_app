import 'package:taxi_app/data/repositories/app_info/app_info_repository.dart';

class FakeAppInfoRepository implements AppInfoRepository {
  @override
  Future<String?> version() async => '1.0.13';
}
