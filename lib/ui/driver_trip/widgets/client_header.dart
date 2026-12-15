import 'package:flutter/material.dart';
import 'package:taxi_app/caracteristicas/calificacion_cliente/presentacion/widgets/calificacion_cliente_badge.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';

/// A quién lleva el conductor y la dirección a la que va ahora.
class ClientHeader extends StatelessWidget {
  const ClientHeader({
    super.key,
    required this.name,
    required this.photoUrl,
    required this.address,
    this.isDestination = false,
    this.clientId,
  });

  final String name;
  final String photoUrl;
  final String address;

  /// [address] es a donde lo lleva, no donde lo recoge.
  final bool isDestination;

  /// Para mostrar el promedio que le dieron otros conductores.
  final String? clientId;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        PartyAvatar(name: name, photoUrl: photoUrl),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  if (clientId != null) ...[
                    const SizedBox(width: 8),
                    CalificacionClienteBadge(clienteId: clientId!),
                  ],
                ],
              ),
              if (address.isNotEmpty) ...[
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      isDestination
                          ? Icons.flag_outlined
                          : Icons.place_outlined,
                      size: 17,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
