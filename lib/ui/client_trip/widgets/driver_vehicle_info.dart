import 'package:flutter/material.dart';

import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/visor_foto_pantalla_completa.dart';

/// Quién llega y en qué: foto, nombre y calificación del conductor, y la placa
/// con el modelo y el color, que es lo que se busca en la calle.
class DriverVehicleInfo extends StatelessWidget {
  const DriverVehicleInfo({
    super.key,
    required this.name,
    required this.photoUrl,
    required this.plate,
    required this.rating,
    this.vehicle = '',
  });

  final String name;
  final String photoUrl;
  final String plate;
  final double rating;

  /// "Chevrolet Spark · Blanco": con la placa, lo que usa el pasajero para
  /// reconocer el vehículo que lo recoge.
  final String vehicle;

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final second = parts.length > 1 ? parts.last[0] : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasPhoto = photoUrl.isNotEmpty;

    return Row(
      children: [
        GestureDetector(
          onTap: hasPhoto
              ? () => mostrarFotoPantallaCompleta(context, photoUrl)
              : null,
          child: CircleAvatar(
            radius: 28,
            backgroundColor: AppColores.brand200,
            backgroundImage: hasPhoto ? NetworkImage(photoUrl) : null,
            child: hasPhoto
                ? null
                : Text(
                    _initials(name),
                    style: const TextStyle(
                      color: AppColores.brand900,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  height: 1.2,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  const Icon(
                    Icons.star_rounded,
                    color: AppColores.primary,
                    size: 17,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    rating.toStringAsFixed(1),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 136),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (plate.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.textPrimary, width: 2),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      plate.toUpperCase(),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        letterSpacing: 1,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ),
              if (vehicle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  vehicle,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
