import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';

/// En el inicio del cliente: su viaje programado o la búsqueda que sigue
/// andando con "Avísame". Si aparece conductor con el inicio a la vista, lo
/// lleva directo al viaje.
class PendingTripBanner extends StatefulWidget {
  const PendingTripBanner({
    super.key,
    required this.trips,
    required this.onDriverFound,
    required this.onView,
    required this.onCancel,
  });

  final List<PendingTrip> trips;
  final ValueChanged<String> onDriverFound;

  /// Volver a la pantalla de la búsqueda.
  final ValueChanged<String> onView;
  final ValueChanged<PendingTrip> onCancel;

  @override
  State<PendingTripBanner> createState() => _PendingTripBannerState();
}

class _PendingTripBannerState extends State<PendingTripBanner> {
  final _opened = <String>{};

  /// `ModalRoute.of` deja esta dependencia: corre de nuevo cuando el inicio
  /// vuelve a estar a la vista. Sin esto, un conductor que acepta con algo
  /// encima (la campana, una promo) no abriría nunca el viaje.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ModalRoute.of(context);
    _scheduleOpen();
  }

  @override
  void didUpdateWidget(PendingTripBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleOpen();
  }

  // El Navigator no admite un push durante el build.
  void _scheduleOpen() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _openFound());

  /// Una sola vez por viaje, y solo con el inicio a la vista: si el cliente
  /// abrió la búsqueda, esa pantalla ya navega por su cuenta.
  void _openFound() {
    for (final trip in widget.trips) {
      if (trip.kind != PendingTripKind.driverFound) continue;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (_opened.add(trip.id)) widget.onDriverFound(trip.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.trips.where(
      (t) => t.kind != PendingTripKind.driverFound,
    );
    if (visible.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          for (final trip in visible)
            _TripRow(
              trip: trip,
              onCancel: () => widget.onCancel(trip),
              onView: trip.kind == PendingTripKind.searching
                  ? () => widget.onView(trip.id)
                  : null,
            ),
        ],
      ),
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.trip, required this.onCancel, this.onView});

  final PendingTrip trip;
  final VoidCallback onCancel;
  final VoidCallback? onView;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final scheduled = trip.kind == PendingTripKind.scheduled;
    final when = trip.scheduledFor;
    final title = !scheduled
        ? 'Seguimos buscando tu conductor'
        : when == null
        ? 'Viaje programado'
        : 'Viaje programado: ${scheduledDateText(when, DateTime.now())}';
    final detail = scheduled
        ? trip.destination
        : 'Te avisaremos apenas lo encontremos.';
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColores.primary),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onView,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(
            children: [
              Icon(
                scheduled
                    ? Icons.event_available_rounded
                    : Icons.notifications_active_rounded,
                color: AppColores.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: palette.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cancelar viaje',
                onPressed: onCancel,
                icon: Icon(Icons.close_rounded, color: palette.errorText),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _weekdays = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _months = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// "Hoy, 3:30 p. m.", "Mañana, …" o "vie 14 nov, …".
String scheduledDateText(DateTime date, DateTime now) {
  // En UTC todos los días duran 24 h: el cambio de hora no corre la cuenta.
  final days = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  final day = days <= 0
      ? 'Hoy'
      : days == 1
      ? 'Mañana'
      : '${_weekdays[date.weekday - 1]} ${date.day} ${_months[date.month - 1]}';
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day, $hour:$minute ${date.hour < 12 ? 'a. m.' : 'p. m.'}';
}
