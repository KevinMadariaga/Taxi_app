import 'package:flutter/material.dart';

import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/visor_foto_pantalla_completa.dart';

/// Quién llega y en qué: foto, nombre y calificación del conductor, y la placa
/// con el modelo y el color, que es lo que se busca en la calle.
class ConductorVehiculoInfo extends StatelessWidget {
  const ConductorVehiculoInfo({
    super.key,
    required this.nombre,
    required this.fotoConductorUrl,
    required this.placa,
    required this.calificacion,
    this.descripcionVehiculo = '',
  });

  final String nombre;
  final String? fotoConductorUrl;
  final String? placa;
  final double calificacion;

  /// "Chevrolet Spark · Blanco": con la placa, lo que usa el pasajero para
  /// reconocer el vehículo que lo recoge.
  final String descripcionVehiculo;

  static String _iniciales(String nombre) {
    final partes = nombre
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty);
    if (partes.isEmpty) return '?';
    final primera = partes.first[0];
    final segunda = partes.length > 1 ? partes.last[0] : '';
    return (primera + segunda).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tieneFoto = fotoConductorUrl != null && fotoConductorUrl!.isNotEmpty;
    final tienePlaca = placa != null && placa!.isNotEmpty;

    return Row(
      children: [
        GestureDetector(
          onTap: tieneFoto
              ? () => mostrarFotoPantallaCompleta(context, fotoConductorUrl!)
              : null,
          child: CircleAvatar(
            radius: 28,
            backgroundColor: AppColores.brand200,
            backgroundImage: tieneFoto ? NetworkImage(fotoConductorUrl!) : null,
            child: tieneFoto
                ? null
                : Text(
                    _iniciales(nombre),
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
                nombre,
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
                    calificacion.toStringAsFixed(1),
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
              if (tienePlaca)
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
                      placa!.toUpperCase(),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        letterSpacing: 1,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ),
              if (descripcionVehiculo.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  descripcionVehiculo,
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
