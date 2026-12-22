import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/utils/result.dart';

/// Estado del conductor para trabajar (`conductores_estado/{uid}`) y desde
/// cuándo rige la comisión (`config/comision`). Lo escribe solo el servidor.
abstract class DriverStatusRepository {
  /// Sin documento emite [DriverStatus.empty].
  Stream<DriverStatus> watch(String uid);

  Stream<CommissionProgram> watchProgram();

  /// Administrador: ids de los conductores con un cobro por revisar.
  Stream<List<String>> watchPendingReview();

  /// Administrador: la entrada en vigor de la comisión. No se deshace.
  Future<Result<void>> activateProgram();

  /// Administrador: el fin de la membresía (RF-72). No se deshace.
  Future<Result<void>> terminateMemberships();
}
