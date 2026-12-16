import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/driver_activation/widgets/driver_activation_screen.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/account_view_model.dart';
import 'account_navigation.dart';

/// Plan, fechas y días que le quedan al conductor.
///
/// Usa el ViewModel de Cuenta, que solo la abre con el perfil ya cargado:
/// leyéndolo aparte, sin red decía "inactiva" aunque no lo estuviera.
class MembershipScreen extends StatelessWidget {
  const MembershipScreen({super.key, required this.viewModel});

  final AccountViewModel viewModel;

  static String _date(DateTime? d) => d == null
      ? '—'
      : '${d.day.toString().padLeft(2, '0')}/'
            '${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: viewModel, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final palette = context.palette;
    final driver = viewModel.profile!.driver;
    final active = driver.membershipActive;
    final days = driver.membershipDays;
    final daysLeft = driver.membershipDaysLeft(DateTime.now())?.clamp(0, 9999);
    final progress = active && days != null && days > 0 && daysLeft != null
        ? (daysLeft / days).clamp(0.0, 1.0)
        : null;
    final color = active ? AppColores.success : AppColores.error;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: 'Mi membresía'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        color.withValues(alpha: 0.10),
                        palette.surface,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: color.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            active
                                ? Icons.workspace_premium_rounded
                                : Icons.lock_clock_outlined,
                            color: color,
                            size: 34,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          active ? 'Membresía activa' : 'Membresía inactiva',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          active
                              ? 'Puedes recibir y aceptar viajes.'
                              : 'No puedes aceptar viajes hasta activarla.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: palette.textSecondary,
                          ),
                        ),
                        if (active && daysLeft != null) ...[
                          const SizedBox(height: 18),
                          Text.rich(
                            TextSpan(
                              text: '$daysLeft',
                              style: TextStyle(
                                fontSize: 40,
                                fontWeight: FontWeight.w900,
                                color: palette.textPrimary,
                              ),
                              children: [
                                TextSpan(
                                  text: daysLeft == 1
                                      ? ' día restante'
                                      : ' días restantes',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        if (progress != null) ...[
                          const SizedBox(height: 14),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 8,
                              backgroundColor: color.withValues(alpha: 0.18),
                              color: color,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SeccionAgrupada(
                    titulo: 'Detalles',
                    children: [
                      FilaDato(
                        icono: Icons.timelapse_rounded,
                        etiqueta: 'Plan contratado',
                        valor: days != null ? daysText(days) : '—',
                      ),
                      FilaDato(
                        icono: Icons.event_available_outlined,
                        etiqueta: 'Inicio',
                        valor: _date(driver.membershipStartedAt),
                      ),
                      FilaDato(
                        icono: Icons.event_busy_outlined,
                        etiqueta: 'Vence',
                        valor: _date(driver.membershipExpiresAt),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  AppButton(
                    label: active ? 'Renovar membresía' : 'Activar membresía',
                    leading: Icons.receipt_long_rounded,
                    onPressed: () => AccountNavigation.push<void>(
                      context,
                      const DriverActivationScreen(),
                    ),
                  ),
                  if (!active) ...[
                    const SizedBox(height: 18),
                    SeccionAgrupada(
                      titulo: '¿Cómo la activo?',
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                          child: Text(
                            'Paga, envía el comprobante y un administrador '
                            'activa tu membresía por los días pagados. '
                            'Escríbenos si tienes dudas.',
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        FilaOpcion(
                          icono: Icons.support_agent_rounded,
                          titulo: 'Hablar con soporte',
                          destacado: true,
                          onTap: () => AccountNavigation.toSupportChat(
                            context,
                            isDriver: true,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
