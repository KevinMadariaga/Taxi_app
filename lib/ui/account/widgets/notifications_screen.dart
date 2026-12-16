import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/notification_topic.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/notifications_view_model.dart';

/// Permiso de avisos y qué quiere recibir el cliente o el conductor.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.isDriver});

  final bool isDriver;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final _vm = NotificationsViewModel(
    isDriver: widget.isDriver,
    settings: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _warn(String title, String message) {
    if (!mounted) return;
    mostrarAvisoAdvertencia(context, titulo: title, mensaje: message);
  }

  Future<void> _requestPermission() async {
    if (await _vm.requestPermission()) return;
    _warn('Permiso no concedido', 'Actívalo desde los ajustes del teléfono.');
  }

  Future<void> _toggle(NotificationTopic topic) async {
    if (await _vm.toggle(topic) is Error) {
      _warn('No se pudo guardar', 'Inténtalo de nuevo.');
    }
  }

  Future<void> _sendTest() async {
    if (!_vm.hasPermission) {
      return _warn(
        'Faltan permisos',
        'Primero activa el permiso de notificaciones.',
      );
    }
    await _vm.sendTest.execute();
    if (!mounted) return;
    if (_vm.sendTest.error) {
      return _warn('No se pudo enviar', 'Inténtalo de nuevo.');
    }
    mostrarAvisoExito(
      context,
      titulo: 'Notificación enviada',
      mensaje: 'Debe aparecer arriba en tu teléfono.',
    );
  }

  static (IconData, String, String) _text(NotificationTopic topic) =>
      switch (topic) {
        NotificationTopic.clientTrips => (
          Icons.local_taxi_outlined,
          'Viajes',
          'Conductor asignado, llegada y estado del viaje',
        ),
        NotificationTopic.clientChat => (
          Icons.chat_bubble_outline_rounded,
          'Mensajes de chat',
          'Lo que te escriba el conductor',
        ),
        NotificationTopic.driverRequests => (
          Icons.notifications_active_outlined,
          'Nuevas solicitudes',
          'Cuando un pasajero pida un viaje cerca',
        ),
        NotificationTopic.driverChat => (
          Icons.chat_bubble_outline_rounded,
          'Mensajes de chat',
          'Lo que te escriba el pasajero durante el viaje',
        ),
        NotificationTopic.promos => (
          Icons.local_offer_outlined,
          'Promociones y novedades',
          'Anuncios, descuentos y nuevas funciones',
        ),
        NotificationTopic.clientSystem || NotificationTopic.driverSystem => (
          Icons.campaign_outlined,
          'Avisos del sistema',
          'Actualizaciones y alertas importantes',
        ),
      };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Notificaciones'),
    body: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _vm.load.completed
          ? _body()
          : const Center(child: CircularProgressIndicator()),
    ),
  );

  Widget _body() => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PermissionCard(
              granted: _vm.hasPermission,
              onEnable: _requestPermission,
            ),
            const SizedBox(height: 22),
            SeccionAgrupada(
              titulo: 'Qué quieres recibir',
              children: [for (final topic in _vm.topics) _row(topic)],
            ),
            const SizedBox(height: 18),
            SeccionAgrupada(
              titulo: 'Prueba',
              children: [
                FilaOpcion(
                  icono: Icons.send_outlined,
                  titulo: 'Enviar notificación de prueba',
                  subtitulo: 'Comprueba que te lleguen los avisos',
                  onTap: _sendTest,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _row(NotificationTopic topic) {
    final (icon, title, detail) = _text(topic);
    return FilaOpcion(
      icono: icon,
      titulo: title,
      subtitulo: detail,
      onTap: () => _toggle(topic),
      trailing: Switch.adaptive(
        value: _vm.isEnabled(topic),
        // El del tema es ámbar: sobre el fondo ámbar no se veía.
        activeThumbColor: AppColores.ink900,
        activeTrackColor: AppColores.primary,
        onChanged: (_) => _toggle(topic),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({required this.granted, required this.onEnable});

  final bool granted;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = granted ? AppColores.success : AppColores.warning;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.10), palette.surface),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              granted
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_off_outlined,
              color: color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  granted
                      ? 'Notificaciones activadas'
                      : 'Notificaciones desactivadas',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  granted
                      ? 'Te avisaremos de lo que elijas abajo.'
                      : 'Actívalas para no perderte tus viajes.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (!granted)
            TextButton(
              onPressed: onEnable,
              style: TextButton.styleFrom(
                foregroundColor: acentoMarca(context),
                iconColor: AppColores.primary,
              ),
              child: const Text(
                'Activar',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }
}
