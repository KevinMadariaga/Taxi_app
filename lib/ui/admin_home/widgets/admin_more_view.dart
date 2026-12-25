import 'package:flutter/material.dart';
import 'package:taxi_app/ui/admin_ads/widgets/admin_ads_screen.dart';
import 'package:taxi_app/ui/admin_message/widgets/admin_message_screen.dart';
import 'package:taxi_app/ui/admin_promotions/widgets/admin_promotions_screen.dart';
import 'package:taxi_app/ui/admin_stats/widgets/admin_stats_screen.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/admin_home/view_models/admin_home_view_model.dart';
import 'package:taxi_app/ui/admin_settings/widgets/admin_settings_screen.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart'
    show StatusTag;
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Lo que se usa de vez en cuando.
class AdminMoreView extends StatelessWidget {
  const AdminMoreView(this.vm, {super.key});

  final AdminHomeViewModel vm;

  Future<void> _toggleAlerts(BuildContext context, bool all) async {
    await vm.setRequestAlerts.execute(all);
    if (!context.mounted) return;
    if (vm.setRequestAlerts.result is Error) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se cambió',
        mensaje: 'Revisa tu conexión e intenta de nuevo.',
      );
    }
  }

  Widget _alerts(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (context, _) {
      final all = vm.notifyAllRequests;
      final busy = vm.setRequestAlerts.running;
      return FilaOpcion(
        icono: Icons.notifications_active_outlined,
        titulo: 'Avisar todas las solicitudes',
        subtitulo: all == false
            ? 'Solo te avisa las que nadie acepta en 3 minutos'
            : 'Cada solicitud nueva y las que nadie acepta',
        trailing: all == null || busy
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            : all
            ? const StatusTag('Encendido', color: AppColores.primary)
            : const StatusTag('Apagado'),
        onTap: all == null || busy ? null : () => _toggleAlerts(context, !all),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    Widget option(IconData icon, String title, String detail, Widget page) =>
        FilaOpcion(
          icono: icon,
          titulo: title,
          subtitulo: detail,
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => page)),
        );
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: appBarNeutra(context, titulo: 'Más'),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              SeccionAgrupada(titulo: 'Avisos', children: [_alerts(context)]),
              const SizedBox(height: 18),
              SeccionAgrupada(
                titulo: 'Publicar',
                children: [
                  option(
                    Icons.send_outlined,
                    'Enviar mensaje',
                    'Notificación a todos, a un grupo o a quienes elijas',
                    const AdminMessageScreen(),
                  ),
                  option(
                    Icons.view_carousel_outlined,
                    'Anuncios',
                    'Los que ven los clientes al abrir la app',
                    const AdminAdsScreen(),
                  ),
                  option(
                    Icons.campaign_outlined,
                    'Promoción',
                    'Notificación y ventana con imagen en el inicio',
                    const AdminPromotionsScreen(),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SeccionAgrupada(
                titulo: 'Ride',
                children: [
                  option(
                    Icons.insights_outlined,
                    'Estadísticas',
                    'Viajes y usuarios por día',
                    const AdminStatsScreen(),
                  ),
                  option(
                    Icons.settings_outlined,
                    'Configuración',
                    'Tu cuenta, la comisión y cerrar sesión',
                    const AdminSettingsScreen(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
