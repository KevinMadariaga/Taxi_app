import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/core/completed_trips_view_model.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/completed_trips_body.dart';
import 'package:taxi_app/ui/core/widgets/paged_list.dart';
import 'package:taxi_app/ui/core/widgets/stars.dart';
import 'package:taxi_app/ui/core/widgets/trip_details_sheet.dart';
import 'package:taxi_app/ui/driver_earnings/widgets/driver_earnings_screen.dart';
import 'package:taxi_app/ui/trip_history/view_models/trip_history_view_model.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'trip_history_card.dart';

/// Viajes completados: la pestaña "Actividad" del cliente y "Viajes" del
/// conductor.
class TripHistoryScreen extends StatefulWidget {
  const TripHistoryScreen({super.key, required this.asDriver, this.driverId});

  final bool asDriver;

  /// Los viajes de este conductor, vistos por el administrador.
  final String? driverId;

  @override
  State<TripHistoryScreen> createState() => _TripHistoryScreenState();
}

class _TripHistoryScreenState extends State<TripHistoryScreen> {
  late final _vm = TripHistoryViewModel(
    auth: context.read(),
    trips: context.read(),
    location: context.read(),
    asDriver: widget.asDriver,
    userId: widget.driverId,
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _openDetails(Trip trip) async {
    final destination = trip.destinationAddress.isEmpty
        ? await _vm.destinationOf(trip)
        : null;
    if (!mounted) return;
    showTripDetailsSheet(
      context,
      listenable: _vm,
      builder: (_) => TripDetailsSheet(
        trip: trip,
        forDriver: widget.asDriver,
        destination: destination,
        footer: trip.cancelledOnRoute
            ? const CancelledOnRouteLabel()
            : _RatingFooter(trip.ratingByClient?.stars ?? 0),
      ),
    );
  }

  void _openEarnings() => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const DriverEarningsScreen()));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) {
      // Sin viajes esta semana puede tener más viejos: conserva los filtros.
      final none = (_vm.trips?.isEmpty ?? false) && !_vm.isBounded;
      return Scaffold(
        backgroundColor: context.palette.background,
        appBar: appBarNeutra(context, titulo: 'Historial de viajes'),
        floatingActionButton: widget.asDriver && widget.driverId == null
            ? AppButton(
                label: 'Ver ganancias',
                leading: Icons.analytics_rounded,
                expand: false,
                onPressed: _openEarnings,
              )
            : null,
        body: CompletedTripsBody(
          vm: _vm,
          loading: const TripHistorySkeleton(),
          // Sin red puede no haber nada de esta semana en el teléfono, pero sí
          // viajes más viejos en "Todos".
          errorHeader: _vm.isBounded
              ? _RangeChips(range: _vm.range, onChanged: _vm.setRange)
              : null,
          empty: none
              ? EmptyTrips(
                  icon: Icons.history_rounded,
                  title: 'Sin viajes registrados',
                  message: widget.driverId == null
                      ? 'Tus viajes completados aparecerán aquí.'
                      : 'Este conductor aún no ha completado viajes.',
                )
              : null,
          child: _list(context),
        ),
      );
    },
  );

  Widget _list(BuildContext context) {
    final trips = _vm.visibleTrips;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RangeChips(range: _vm.range, onChanged: _vm.setRange),
              if (widget.asDriver) _Summary(trips),
            ],
          ),
        ),
        if (trips.isEmpty)
          SliverToBoxAdapter(
            child: EmptyTrips(
              icon: Icons.event_busy_rounded,
              title: 'Sin viajes en este rango',
              message:
                  'No hay viajes completados en "${_vm.range.label}". Prueba '
                  'con otro filtro.',
            ),
          ),
        SliverPadding(
          // Dentro del inicio del cliente la barra flota encima de la lista; en
          // el del conductor, el botón de ganancias.
          padding: EdgeInsets.fromLTRB(
            12,
            widget.asDriver ? 4 : 12,
            12,
            MediaQuery.paddingOf(context).bottom + (widget.asDriver ? 90 : 24),
          ),
          sliver: widget.asDriver
              ? SliverList.builder(
                  itemCount: trips.length,
                  itemBuilder: (_, i) => _card(trips[i]),
                )
              : SliverToBoxAdapter(
                  child: PagedList(
                    count: trips.length,
                    filter: _vm.range,
                    boxed: false,
                    builder: (_, i) => _card(trips[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _card(Trip trip) => TripHistoryCard(
    key: ValueKey(trip.id),
    trip: trip,
    destination: _vm.destinationOf,
    onTap: () => _openDetails(trip),
  );
}

class _RatingFooter extends StatelessWidget {
  const _RatingFooter(this.stars);

  final double stars;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 4,
    children: [
      Stars(value: stars, size: 30),
      Text(
        stars > 0 ? '${stars.toStringAsFixed(1)} / 5' : 'Sin calificación',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: context.palette.textSecondary,
        ),
      ),
    ],
  );
}

class _RangeChips extends StatelessWidget {
  const _RangeChips({required this.range, required this.onChanged});

  final HistoryRange range;
  final ValueChanged<HistoryRange> onChanged;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          for (final option in HistoryRange.values)
            ChipSeleccion(
              texto: option.label,
              seleccionado: option == range,
              onSeleccionar: () => onChanged(option),
            ),
        ],
      ),
    ),
  );
}

/// Viajes, calificación y lo ganado en lo que se está mirando.
class _Summary extends StatelessWidget {
  const _Summary(this.trips);

  final List<Trip> trips;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rating = averageStars(trips);
    final completed = [
      for (final trip in trips)
        if (!trip.cancelledOnRoute) trip,
    ];
    final earned = completed.fold(0.0, (sum, trip) => sum + trip.fare);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Row(
        children: [
          _item(
            palette,
            icon: Icons.directions_car_rounded,
            value: '${completed.length}',
            label: 'Viajes',
          ),
          _item(
            palette,
            icon: Icons.star_rounded,
            value: rating.count > 0 ? rating.average.toStringAsFixed(1) : '–',
            label: 'Calificación',
          ),
          _item(
            palette,
            icon: Icons.payments_rounded,
            value: '\$${formatCurrency(earned)}',
            label: 'Ganado',
            color: palette.successText,
          ),
        ],
      ),
    );
  }

  static Widget _item(
    AppPalette palette, {
    required IconData icon,
    required String value,
    required String label,
    Color color = AppColores.primary,
  }) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        spacing: 4,
        children: [
          Icon(icon, color: color, size: 22),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
          ),
        ],
      ),
    ),
  );
}
