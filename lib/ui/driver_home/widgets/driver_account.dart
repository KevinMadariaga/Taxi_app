import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

import 'driver_home_navigation.dart';

/// Pestaña "Cuenta" del conductor. Solo presentación: los datos y el cambio
/// de rol siguen en `PaginaPerfilUsuario` (legacy).
class DriverAccount extends StatelessWidget {
  const DriverAccount({
    super.key,
    required this.name,
    required this.photo,
    required this.rating,
    required this.ratingCount,
    required this.vehicle,
    required this.isMoto,
    required this.isMembershipActive,
    required this.membershipDaysLeft,
    required this.onMembership,
    required this.onProfile,
    required this.onVehicle,
    required this.onSettings,
    required this.onSwitchToClient,
  });

  final String name;
  final ImageProvider? photo;
  final double rating;
  final int ratingCount;
  final String vehicle;
  final bool isMoto;
  final bool isMembershipActive;

  /// `null` si no se sabe cuándo vence.
  final int? membershipDaysLeft;

  final VoidCallback onMembership;
  final VoidCallback onProfile;

  /// `null` mientras se guarda otro cambio.
  final VoidCallback? onVehicle;
  final VoidCallback onSettings;
  final VoidCallback? onSwitchToClient;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                name: name,
                photo: photo,
                rating: rating,
                ratingCount: ratingCount,
              ),
              _Membership(
                isActive: isMembershipActive,
                daysLeft: membershipDaysLeft,
                onTap: onMembership,
              ),
              _Group([
                _Option(
                  icon: Icons.person_outline_rounded,
                  title: 'Información del perfil',
                  onTap: onProfile,
                ),
                _Option(
                  icon: isMoto
                      ? Icons.two_wheeler_rounded
                      : Icons.directions_car_outlined,
                  title: 'Vehículo',
                  subtitle: vehicle,
                  onTap: onVehicle,
                ),
              ]),
              _Group([
                _Option(
                  icon: Icons.shield_outlined,
                  title: 'Seguridad',
                  onTap: () => DriverHomeNavigation.toSafety(context),
                ),
                _Option(
                  icon: Icons.help_outline_rounded,
                  title: 'Ayuda',
                  onTap: () => DriverHomeNavigation.toHelp(context),
                ),
                _Option(
                  icon: Icons.headset_mic_outlined,
                  title: 'Soporte',
                  onTap: () => DriverHomeNavigation.toSupport(context),
                ),
              ]),
              _Group([
                _Option(
                  icon: Icons.notifications_none_rounded,
                  title: 'Notificaciones',
                  onTap: () => DriverHomeNavigation.toNotifications(context),
                ),
                _Option(
                  icon: Icons.tune_rounded,
                  title: 'Configuración',
                  onTap: onSettings,
                ),
                _Option(
                  icon: Icons.swap_horiz_rounded,
                  title: 'Volver a ser cliente',
                  onTap: onSwitchToClient,
                ),
              ]),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.photo,
    required this.rating,
    required this.ratingCount,
  });

  final String name;
  final ImageProvider? photo;
  final double rating;
  final int ratingCount;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final photo = this.photo;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: AppColores.primary,
            // Decodificada chica: una foto de cámara entera ocupa decenas
            // de MB para pintar este círculo.
            foregroundImage: photo == null
                ? null
                : ResizeImage(photo, width: 180),
            onForegroundImageError: photo == null ? null : (_, _) {},
            child: Text(
              name.isEmpty ? 'C' : name.characters.first.toUpperCase(),
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColores.ink900,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 22,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (ratingCount > 0) ...[
                      const Icon(
                        Icons.star_rounded,
                        size: 18,
                        color: AppColores.primary,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Text(
                        ratingCount == 0
                            ? 'Aún sin calificaciones'
                            : '${rating.toStringAsFixed(1)} · $ratingCount '
                                  '${ratingCount == 1 ? 'calificación' : 'calificaciones'}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Membership extends StatelessWidget {
  const _Membership({
    required this.isActive,
    required this.daysLeft,
    required this.onTap,
  });

  final bool isActive;
  final int? daysLeft;
  final VoidCallback onTap;

  String get _detail {
    if (!isActive) return 'Actívala para recibir viajes';
    return switch (daysLeft) {
      null => 'Puedes recibir viajes',
      0 => 'Vence en menos de un día',
      1 => 'Te queda 1 día',
      final days => 'Te quedan $days días',
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isActive
            ? BorderSide(color: palette.borderSubtle)
            : const BorderSide(color: AppColores.error, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Row(
            children: [
              Icon(
                isActive ? Icons.check_circle_rounded : Icons.error_rounded,
                size: 26,
                color: isActive ? AppColores.success : AppColores.error,
              ),
              const SizedBox(width: 12),
              Expanded(
                // Con letra grande el detalle baja a otra línea.
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    Text(
                      isActive ? 'Membresía activa' : 'Membresía inactiva',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      _detail,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.options);

  final List<Widget> options;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, option) in options.indexed) ...[
            if (i > 0)
              Divider(height: 1, thickness: 1, color: palette.borderSubtle),
            option,
          ],
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final subtitle = this.subtitle;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 24, color: palette.textPrimary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: palette.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
