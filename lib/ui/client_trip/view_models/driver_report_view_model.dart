import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/report/report_repository.dart';
import 'package:taxi_app/utils/command.dart';

/// Reporte de un problema con el conductor.
class DriverReportViewModel extends ChangeNotifier {
  DriverReportViewModel({
    required this.tripId,
    required this.clientId,
    required this.driverName,
    required ReportRepository reports,
  }) {
    send = Command1(
      (comment) => reports.reportDriver(
        tripId: tripId,
        clientId: clientId,
        driverName: driverName,
        // En el orden de la lista, no en el que se tocaron.
        reasons: [
          for (final r in reasons)
            if (selected.contains(r)) r,
        ],
        comment: comment.trim(),
      ),
    );
  }

  /// Se guardan tal cual: los lee el panel del administrador.
  static const reasons = [
    'Conducción peligrosa',
    'No siguió la ruta',
    'Comportamiento inadecuado',
    'Vehículo en mal estado',
    'Cobro incorrecto',
    'Otro',
  ];

  final String tripId;
  final String clientId;
  final String driverName;
  final selected = <String>{};

  /// Recibe el comentario.
  late final Command1<void, String> send;

  void toggle(String reason) {
    if (!selected.remove(reason)) selected.add(reason);
    notifyListeners();
  }
}
