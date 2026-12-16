import 'package:flutter/material.dart';
import 'package:taxi_app/caracteristicas/anuncios/presentacion/vistas/admin_anuncios_screen.dart';
import 'package:taxi_app/caracteristicas/anuncios/presentacion/vistas/promociones_admin_screen.dart';
import 'package:taxi_app/caracteristicas/estadisticas/presentacion/vistas/estadisticas_admin_screen.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/admin_settings/widgets/admin_settings_screen.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Lo que se usa de vez en cuando.
class AdminMoreView extends StatelessWidget {
  const AdminMoreView({super.key});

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
              SeccionAgrupada(
                titulo: 'Publicar',
                children: [
                  option(
                    Icons.view_carousel_outlined,
                    'Anuncios',
                    'Los que ven los clientes al abrir la app',
                    const AdminAnunciosScreen(),
                  ),
                  option(
                    Icons.campaign_outlined,
                    'Promoción',
                    'Aviso a clientes o conductores',
                    const PromocionesAdminScreen(),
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
                    const EstadisticasAdminScreen(),
                  ),
                  option(
                    Icons.settings_outlined,
                    'Configuración',
                    'Tu cuenta y cerrar sesión',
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
