import 'package:flutter/material.dart';

import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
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
    this.vehiclePhotoUrl = '',
    this.isMoto,
  });

  final String name;
  final String photoUrl;
  final String plate;
  final double rating;

  /// "Chevrolet Spark · Blanco": con la placa, lo que usa el pasajero para
  /// reconocer el vehículo que lo recoge.
  final String vehicle;

  /// Foto del vehículo, sobre la placa.
  final String vehiclePhotoUrl;

  /// Qué dibujo va si no hay foto o no carga; `null` = ni foto ni dibujo.
  final bool? isMoto;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Row(
      children: [
        PartyAvatar(name: name, photoUrl: photoUrl),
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
              if (isMoto case final moto?) ...[
                _VehicleImage(photoUrl: vehiclePhotoUrl, isMoto: moto),
                const SizedBox(height: 4),
              ],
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

/// Foto del vehículo, que se amplía al tocarla. Mientras carga, o si falta, el
/// dibujo del carro o la moto.
class _VehicleImage extends StatelessWidget {
  const _VehicleImage({required this.photoUrl, required this.isMoto});

  final String photoUrl;
  final bool isMoto;

  static const _size = Size(80, 50);

  @override
  Widget build(BuildContext context) {
    final drawing = Image.asset(
      isMoto ? 'assets/img/moto.png' : 'assets/img/carro.png',
      width: _size.width,
      height: _size.height,
      // Las dos imágenes son cuadradas: la del carro trae aire arriba y abajo,
      // que se recorta para que no quede pequeño.
      fit: isMoto ? BoxFit.contain : BoxFit.cover,
      cacheWidth: 320,
      semanticLabel: isMoto ? 'Moto' : 'Carro',
    );
    if (photoUrl.isEmpty) return drawing;
    return GestureDetector(
      onTap: () => mostrarFotoPantallaCompleta(context, photoUrl),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          photoUrl,
          width: _size.width,
          height: _size.height,
          fit: BoxFit.cover,
          cacheWidth: 320,
          gaplessPlayback: true,
          semanticLabel: 'Foto del vehículo',
          frameBuilder: (_, child, frame, _) => frame == null ? drawing : child,
          errorBuilder: (_, _, _) => drawing,
        ),
      ),
    );
  }
}
