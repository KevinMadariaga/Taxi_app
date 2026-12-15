import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/campana_notificaciones.dart';
import 'package:taxi_app/ui/core/widgets/map_button_colors.dart';

/// Conductor y campana de avisos, flotando sobre el mapa.
class DriverHeader extends StatelessWidget {
  const DriverHeader({
    super.key,
    required this.name,
    required this.photoUrl,
    required this.rating,
    required this.ratingCount,
    this.profileKey,
  });

  final String name;
  final String? photoUrl;
  final double rating;
  final int ratingCount;

  /// Parte que ilumina el recorrido de la primera vez.
  final Key? profileKey;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Material(
            key: profileKey,
            color: palette.surface,
            elevation: 3,
            shadowColor: Colors.black45,
            borderRadius: BorderRadius.circular(32),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 18, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Avatar(name: name, url: photoUrl ?? ''),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        _Rating(rating: rating, count: ratingCount),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: mapButtonColors(context).background,
          elevation: 3,
          shadowColor: Colors.black45,
          shape: const CircleBorder(),
          child: CampanaNotificaciones(
            color: mapButtonColors(context).foreground,
          ),
        ),
      ],
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating({required this.rating, required this.count});

  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: context.palette.textSecondary,
    );
    if (count == 0) {
      return Text(
        'Aún sin calificaciones',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star_rounded, size: 16, color: AppColores.primary),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            '${rating.clamp(0, 5).toStringAsFixed(1)} · $count '
            '${count == 1 ? 'calificación' : 'calificaciones'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.url});

  final String name;
  final String url;

  static const _size = 44.0;

  @override
  Widget build(BuildContext context) {
    final initial = Container(
      width: _size,
      height: _size,
      decoration: const BoxDecoration(
        color: AppColores.primary,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? 'C' : name[0].toUpperCase(),
        textScaler: TextScaler.noScaling,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColores.ink900,
        ),
      ),
    );
    if (url.isEmpty) return initial;
    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: url,
        width: _size,
        height: _size,
        fit: BoxFit.cover,
        memCacheWidth: 132,
        memCacheHeight: 132,
        placeholder: (_, _) => initial,
        errorWidget: (_, _, _) => initial,
      ),
    );
  }
}
