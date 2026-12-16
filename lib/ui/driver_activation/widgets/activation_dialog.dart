import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/driver_activation/view_models/driver_activation_view_model.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Al conductor que se quiere conectar sin membresía. Se puede cerrar: puede
/// seguir mirando la app sin activar el servicio.
///
/// [onActivate] abre los datos de pago encima, sin cerrarla.
Future<void> showActivationDialog(
  BuildContext context, {
  required VoidCallback onActivate,
  required VoidCallback onSwitchToClient,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ActivationDialog(
    onActivate: onActivate,
    onSwitchToClient: onSwitchToClient,
  ),
);

class _ActivationDialog extends StatelessWidget {
  const _ActivationDialog({
    required this.onActivate,
    required this.onSwitchToClient,
  });

  final VoidCallback onActivate;
  final VoidCallback onSwitchToClient;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConCerrar(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const EncabezadoIcono(
                  icono: Icons.local_taxi_rounded,
                  titulo: 'Bienvenido a Ride',
                  descripcion:
                      'Ya eres conductor. Activa tu servicio para empezar '
                      'a recibir viajes de pasajeros cerca de ti.',
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: palette.background,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.borderSubtle),
                  ),
                  child: Column(
                    children: [
                      const _Step(
                        icono: Icons.payments_outlined,
                        titulo: 'Paga la membresía',
                        detalle: 'Por Nequi o Bancolombia.',
                      ),
                      Divider(height: 1, indent: 58, color: palette.divider),
                      const _Step(
                        icono: Icons.receipt_long_outlined,
                        titulo: 'Envía el comprobante',
                        detalle: 'Una foto o la captura, desde la app.',
                      ),
                      Divider(height: 1, indent: 58, color: palette.divider),
                      const _Step(
                        icono: Icons.notifications_active_outlined,
                        titulo: 'Te avisamos al activarla',
                        detalle:
                            'Un administrador la revisa y te llega la '
                            'notificación para conectarte.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.sell_outlined,
                      size: 16,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Valor de la activación: '
                        '\$${formatCurrency(activationPrice)}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                AppButton(
                  label: 'Activar servicio',
                  leading: Icons.bolt_rounded,
                  onPressed: onActivate,
                ),
                const SizedBox(height: 10),
                AppButton(
                  label: 'Volver a ser cliente',
                  leading: Icons.person_outline_rounded,
                  secondary: true,
                  height: 48,
                  onPressed: onSwitchToClient,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.icono,
    required this.titulo,
    required this.detalle,
  });

  final IconData icono;
  final String titulo;
  final String detalle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColores.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icono, size: 19, color: AppColores.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  detalle,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.3,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
