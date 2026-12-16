import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/core/completed_trips_view_model.dart';
import 'package:taxi_app/ui/core/widgets/completed_trips_body.dart';
import 'package:taxi_app/ui/core/widgets/stars.dart';
import 'package:taxi_app/ui/driver_comments/view_models/driver_comments_view_model.dart';
import 'package:taxi_app/utils/colombia_time.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Comentarios de los pasajeros, con el promedio de estrellas arriba.
class DriverCommentsScreen extends StatefulWidget {
  const DriverCommentsScreen({super.key, this.driverId});

  /// Los de este conductor, vistos por el administrador.
  final String? driverId;

  @override
  State<DriverCommentsScreen> createState() => _DriverCommentsScreenState();
}

class _DriverCommentsScreenState extends State<DriverCommentsScreen> {
  late final _vm = DriverCommentsViewModel(
    auth: context.read(),
    trips: context.read(),
    userId: widget.driverId,
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Comentarios de clientes'),
    body: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final comments = _vm.comments;
        return CompletedTripsBody(
          vm: _vm,
          empty: comments.isEmpty
              ? EmptyTrips(
                  icon: Icons.rate_review_outlined,
                  title: widget.driverId == null
                      ? 'Aún no tienes comentarios'
                      : 'Aún no tiene comentarios',
                  message:
                      'Cuando un pasajero califique un viaje y deje un '
                      'comentario, aparecerá aquí.',
                )
              : null,
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            itemCount: comments.length + 1,
            itemBuilder: (_, i) => Padding(
              padding: EdgeInsets.only(bottom: i == 0 ? 20 : 12),
              child: i == 0 ? _Summary(comments) : _Comment(comments[i - 1]),
            ),
          ),
        );
      },
    ),
  );
}

class _Summary extends StatelessWidget {
  const _Summary(this.comments);

  final List<Trip> comments;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rating = averageStars(comments);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          AppColores.primary.withValues(alpha: 0.10),
          palette.surface,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColores.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        spacing: 14,
        children: [
          Text(
            // Ya es enorme: ampliado no dejaba sitio a las estrellas.
            textScaler: TextScaler.noScaling,
            rating.count > 0 ? rating.average.toStringAsFixed(1) : '–',
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              height: 1,
              color: palette.textPrimary,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Stars(value: rating.average, size: 20),
                Text(
                  comments.length == 1
                      ? '1 comentario de pasajeros'
                      : '${comments.length} comentarios de pasajeros',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Comment extends StatelessWidget {
  const _Comment(this.trip);

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final passenger = DriverCommentsViewModel.passengerOf(trip);
    final rating = trip.ratingByClient!;
    final date = DriverCommentsViewModel.dateOf(trip);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Row(
            spacing: 12,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: AppColores.primary.withValues(alpha: 0.18),
                foregroundColor: acentoMarca(context),
                child: Text(
                  passenger[0].toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      passenger,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (rating.stars > 0)
                          Stars(value: rating.stars, size: 15),
                        if (date != null)
                          Text(
                            DateFormat('dd/MM/yyyy').format(colombiaTime(date)),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: palette.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                const Icon(
                  Icons.format_quote_rounded,
                  size: 20,
                  color: AppColores.primary,
                ),
                Expanded(
                  child: Text(
                    rating.comment,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
