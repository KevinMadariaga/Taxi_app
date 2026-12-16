import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/ui/admin_home/view_models/admin_home_view_model.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Lo que requiere atención, de lo más a lo menos urgente. Con [limit] solo
/// los primeros.
class PendingList extends StatelessWidget {
  const PendingList({
    super.key,
    required this.vm,
    required this.onOpen,
    this.limit,
  });

  final AdminHomeViewModel vm;
  final ValueChanged<PendingKind> onOpen;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final pending = vm.pending;
    if (pending.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          vm.isLoading
              ? 'Revisando lo pendiente…'
              : 'Todo al día. Aquí aparece lo que necesite tu atención.',
          style: TextStyle(fontSize: 14, color: context.palette.textSecondary),
        ),
      );
    }
    return Column(
      children: [
        for (final kind in pending.take(limit ?? pending.length))
          FilaOpcion(
            icono: _icon(kind),
            titulo: _title(kind),
            subtitulo: _subtitle(kind),
            peligro: kind == PendingKind.waitingTrips,
            onTap: () => onOpen(kind),
          ),
      ],
    );
  }

  static IconData _icon(PendingKind kind) => switch (kind) {
    PendingKind.waitingTrips => Icons.hourglass_bottom_rounded,
    PendingKind.activations => Icons.person_add_alt_1_rounded,
    PendingKind.reports => Icons.flag_outlined,
    PendingKind.messages => Icons.chat_bubble_outline_rounded,
    PendingKind.expiring => Icons.event_busy_outlined,
    PendingKind.suggestions => Icons.lightbulb_outline_rounded,
  };

  String _title(PendingKind kind) {
    final count = vm.countOf(kind);
    final one = count == 1;
    return switch (kind) {
      PendingKind.waitingTrips =>
        one ? 'Nadie ha aceptado un viaje' : 'Nadie ha aceptado $count viajes',
      PendingKind.activations =>
        one
            ? '1 conductor quiere activarse'
            : '$count conductores quieren activarse',
      PendingKind.reports =>
        one ? '1 reporte sin revisar' : '$count reportes sin revisar',
      PendingKind.messages =>
        one ? '1 mensaje sin responder' : '$count mensajes sin responder',
      PendingKind.expiring =>
        one ? '1 membresía vence pronto' : '$count membresías vencen pronto',
      PendingKind.suggestions =>
        one ? '1 sugerencia nueva' : '$count sugerencias nuevas',
    };
  }

  String? _subtitle(PendingKind kind) {
    switch (kind) {
      case PendingKind.waitingTrips:
        return waitingText(vm.waitingTrips.first, vm.now);
      case PendingKind.activations:
        final receipts = vm.activations
            .where((d) => d.receiptUrl.isNotEmpty)
            .length;
        if (receipts > 0) {
          return receipts == 1
              ? '1 ya envió el comprobante'
              : '$receipts ya enviaron el comprobante';
        }
        return vm.activations.map((d) => d.name).take(2).join(', ');
      case PendingKind.expiring:
        final first = vm.expiring.first;
        return '${first.name}: ${membershipText(first, vm.now).toLowerCase()}';
      case PendingKind.reports ||
          PendingKind.messages ||
          PendingKind.suggestions:
        return null;
    }
  }
}

/// "Busca hace 4 min · Hospital".
String waitingText(LiveTrip trip, DateTime now) => [
  'Busca hace ${trip.searchingFor(now).inMinutes} min',
  if (trip.trip.destinationAddress.isNotEmpty) trip.trip.destinationAddress,
].join(' · ');

/// Los viajes que nadie ha aceptado: quién pide, a dónde y por cuánto.
Future<void> showWaitingTrips(BuildContext context, AdminHomeViewModel vm) =>
    showAdminSheet(
      context,
      title: 'Nadie los ha aceptado',
      listenable: vm,
      builder: (_) => Column(
        children: [
          if (vm.waitingTrips.isEmpty)
            const FilaOpcion(
              icono: Icons.check_rounded,
              titulo: 'Ya no hay viajes esperando',
            ),
          for (final waiting in vm.waitingTrips)
            FilaDato(
              icono: waiting.trip.isMoto
                  ? Icons.two_wheeler_rounded
                  : Icons.directions_car_outlined,
              etiqueta: [
                if (waiting.trip.client.name.isNotEmpty)
                  waiting.trip.client.name,
                if (waiting.trip.fare > 0)
                  'Ofrece \$${formatCurrency(waiting.trip.fare)}',
              ].join(' · '),
              valor: waitingText(waiting, vm.now),
            ),
        ],
      ),
    );

/// Hoja inferior del panel, con título y el contenido al día.
Future<void> showAdminSheet(
  BuildContext context, {
  required String title,
  required Listenable listenable,
  required WidgetBuilder builder,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: context.palette.surface,
  constraints: const BoxConstraints(maxWidth: 560),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: context.palette.textPrimary,
              ),
            ),
            ListenableBuilder(
              listenable: listenable,
              builder: (context, _) => builder(context),
            ),
          ],
        ),
      ),
    ),
  ),
);
