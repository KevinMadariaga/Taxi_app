import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/verified_badge.dart';

/// Foto, nombre, modo, viajes y calificación, de cliente y de conductor.
class AccountHeader extends StatelessWidget {
  const AccountHeader({
    super.key,
    required this.isDriver,
    required this.name,
    required this.photoUrl,
    required this.trips,
    required this.rating,
    this.photoPending = false,
    this.verified = false,
  });

  final bool isDriver;
  final String name;
  final String photoUrl;

  /// `null` mientras carga o sin datos, igual que [rating].
  final int? trips;
  final double? rating;

  /// Foto que los clientes todavía no ven: falta que la apruebe un
  /// administrador (002 RF-27).
  final bool photoPending;

  /// Identidad validada: insignia junto al nombre.
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          _Avatar(url: photoUrl, size: 96),
          if (photoPending) ...[
            const SizedBox(height: 10),
            const _Chip(
              icon: Icons.hourglass_top_rounded,
              text: 'Pendiente de aprobación',
            ),
          ],
          const SizedBox(height: 14),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Flexible(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              if (verified) const VerifiedBadge(),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              isDriver
                  ? const _Chip(
                      icon: Icons.local_taxi_rounded,
                      text: 'Conductor',
                    )
                  : const _Chip(icon: Icons.person_rounded, text: 'Pasajero'),
            ],
          ),
          const SizedBox(height: 18),
          _Stats(trips: trips, rating: rating),
        ],
      ),
    );
  }
}

/// Foto decodificada al tamaño en pantalla: una de cámara entera ocupa
/// decenas de MB en memoria para pintar un círculo de ~100 px.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.size});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final empty = ColoredBox(
      color: palette.grey200,
      child: Icon(
        Icons.person_rounded,
        size: size * 0.5,
        color: palette.textSecondary,
      ),
    );

    return Semantics(
      label: 'Foto de perfil',
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColores.brand400, AppColores.brand500],
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: palette.surface,
          ),
          child: ClipOval(
            child: SizedBox.square(
              dimension: size,
              child: url.isEmpty
                  ? empty
                  : CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      memCacheWidth:
                          (size * MediaQuery.devicePixelRatioOf(context))
                              .round(),
                      fadeInDuration: const Duration(milliseconds: 150),
                      placeholder: (_, _) => empty,
                      errorWidget: (_, _, _) => empty,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "12 Viajes | ★4.8 Calificación". "–" mientras carga o sin datos.
class _Stats extends StatelessWidget {
  const _Stats({required this.trips, required this.rating});

  final int? trips;
  final double? rating;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: palette.borderSubtle),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _Stat(value: trips?.toString() ?? '–', label: 'Viajes'),
            ),
            VerticalDivider(width: 1, color: palette.borderSubtle),
            Expanded(
              child: _Stat(
                value: rating?.toStringAsFixed(1) ?? '–',
                label: 'Calificación',
                withStar: rating != null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.value,
    required this.label,
    this.withStar = false,
  });

  final String value;
  final String label;
  final bool withStar;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (withStar)
                const Icon(
                  Icons.star_rounded,
                  size: 18,
                  color: AppColores.primary,
                ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 13, color: palette.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColores.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColores.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
