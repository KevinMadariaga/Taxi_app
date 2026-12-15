import 'package:flutter/material.dart';

import 'package:taxi_app/caracteristicas/calificacion_cliente/presentacion/widgets/calificacion_cliente_badge.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/visor_foto_pantalla_completa.dart';

/// Avatar + nombre + dirección del cliente — renderizado inline en la
/// tarjeta (antes solo aparecía si el conductor abría el sheet de
/// detalles, wireado además solo en la fase de recogida).
class ClienteHeaderRow extends StatelessWidget {
  const ClienteHeaderRow({
    super.key,
    required this.nombre,
    required this.photoUrl,
    required this.direccion,
    this.esDestino = false,
    this.clienteId,
  });

  final String nombre;
  final String? photoUrl;
  final String direccion;

  /// [direccion] es a donde lo lleva, no donde lo recoge.
  final bool esDestino;

  /// Para mostrar el promedio que otros conductores le dieron al cliente.
  final String? clienteId;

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
    final tienePhoto = photoUrl != null && photoUrl!.isNotEmpty;

    return Row(
      children: [
        GestureDetector(
          onTap: tienePhoto
              ? () => mostrarFotoPantallaCompleta(context, photoUrl!)
              : null,
          child: CircleAvatar(
            radius: 28,
            backgroundColor: AppColores.brand200,
            backgroundImage: tienePhoto ? NetworkImage(photoUrl!) : null,
            child: tienePhoto
                ? null
                : Text(
                    _iniciales(nombre),
                    style: const TextStyle(
                      color: AppColores.brand900,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        color: context.palette.textPrimary,
                      ),
                    ),
                  ),
                  if (clienteId != null) ...[
                    const SizedBox(width: 8),
                    CalificacionClienteBadge(clienteId: clienteId!),
                  ],
                ],
              ),
              if (direccion.isNotEmpty) ...[
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      esDestino ? Icons.flag_outlined : Icons.place_outlined,
                      size: 17,
                      color: context.palette.textSecondary,
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        direccion,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                          color: context.palette.textSecondary,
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
