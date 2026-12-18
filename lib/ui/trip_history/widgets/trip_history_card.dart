import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/utils/colombia_time.dart';

/// Un viaje del historial: destino, fecha, valor y calificación.
class TripHistoryCard extends StatelessWidget {
  const TripHistoryCard({
    super.key,
    required this.trip,
    required this.destination,
    required this.onTap,
  });

  final Trip trip;

  /// Solo se espera si el viaje no trae la dirección.
  final Future<String> Function(Trip trip) destination;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final finished = trip.finishedAt;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              spacing: 12,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColores.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    trip.isMoto
                        ? Icons.two_wheeler_rounded
                        : Icons.directions_car_rounded,
                    color: AppColores.primary,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      trip.destinationAddress.isNotEmpty
                          ? _title(palette, trip.destinationAddress)
                          : FutureBuilder(
                              future: destination(trip),
                              builder: (_, snapshot) =>
                                  _title(palette, snapshot.data ?? 'Destino'),
                            ),
                      Text(
                        finished == null
                            ? 'Fecha no disponible'
                            : DateFormat(
                                'dd/MM/yyyy HH:mm',
                              ).format(colombiaTime(finished)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 6,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 90),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '\$${formatCurrency(trip.fare)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: trip.cancelledOnRoute
                                ? palette.textSecondary
                                : palette.successText,
                            decoration: trip.cancelledOnRoute
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ),
                    trip.cancelledOnRoute
                        ? const CancelledOnRouteLabel()
                        : _Rating(trip.ratingByClient?.stars ?? 0),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _title(AppPalette palette, String text) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontWeight: FontWeight.w800,
      fontSize: 15,
      color: palette.textPrimary,
    ),
  );
}

class _Rating extends StatelessWidget {
  const _Rating(this.stars);

  /// 0 = sin calificar.
  final double stars;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rated = stars > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: rated
            ? AppColores.primary.withValues(alpha: 0.15)
            : palette.grey200,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 3,
        children: [
          Icon(
            Icons.star_rounded,
            size: 14,
            color: rated ? AppColores.primary : palette.grey600,
          ),
          Text(
            rated ? stars.toStringAsFixed(1) : '–',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: rated ? palette.textPrimary : palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// La lista mientras carga.
class TripHistorySkeleton extends StatelessWidget {
  const TripHistorySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (var i = 0; i < 6; i++)
          Container(
            height: 76,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.borderSubtle),
            ),
            child: Row(
              spacing: 12,
              children: [
                _box(palette, width: 46, height: 46, radius: 14),
                Expanded(child: _box(palette, height: 16)),
                _box(palette, width: 52, height: 16),
              ],
            ),
          ),
      ],
    );
  }

  static Widget _box(
    AppPalette palette, {
    double? width,
    required double height,
    double radius = 4,
  }) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: palette.grey200,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// "Cancelado en ruta": se canceló con el pasajero a bordo.
class CancelledOnRouteLabel extends StatelessWidget {
  const CancelledOnRouteLabel({super.key});

  @override
  Widget build(BuildContext context) => Text(
    'Cancelado en ruta',
    style: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: context.palette.errorText,
    ),
  );
}
