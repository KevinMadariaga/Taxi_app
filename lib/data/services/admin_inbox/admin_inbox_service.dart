import 'package:taxi_app/core/services/reportes_service.dart';
import 'package:taxi_app/core/services/soporte_chat_service.dart';
import 'package:taxi_app/core/services/sugerencias_service.dart';
import 'package:taxi_app/data/services/notifications/support_alerts_service.dart';

/// Reportes, mensajes y sugerencias sin revisar, y sus avisos en el teléfono.
// ponytail: delega en core porque los comparte `AdminHubScreen` (legacy); se
// unen al migrarla.
class AdminInboxService {
  Stream<int> watchReports() => ReportesService.instance.watchNoVistosCount();

  Stream<int> watchMessages() =>
      SoporteChatService().watchChatsConMensajesNuevosCount();

  Stream<int> watchSuggestions() =>
      SugerenciasService.instance.watchNoVistasCount();

  Future<void> startAlerts() => SupportAlertsService.instance.watchAdmin();

  void stopAlerts() => SupportAlertsService.instance.stopWatchingAdmin();
}
