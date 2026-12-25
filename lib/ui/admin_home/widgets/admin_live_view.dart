import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/admin_home/view_models/admin_home_view_model.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'admin_map.dart';
import 'admin_navigation.dart';
import 'pending_list.dart';
import 'request_sheet.dart';

/// Inicio del panel: la ciudad en vivo y, abajo, lo que requiere atención. En
/// pantallas anchas los pendientes van al lado, completos.
class AdminLiveView extends StatelessWidget {
  const AdminLiveView({
    super.key,
    required this.vm,
    required this.onOpen,
    required this.onOpenInbox,
  });

  final AdminHomeViewModel vm;
  final ValueChanged<PendingKind> onOpen;
  final VoidCallback onOpenInbox;

  static const _visibleRows = 3;

  Widget _map(BuildContext context, EdgeInsets padding) => AdminMap(
    drivers: vm.visibleDrivers,
    trips: vm.visibleTrips,
    requests: vm.visibleRequests,
    now: vm.now,
    padding: padding,
    onDriverTap: (id) => AdminNavigation.toDriver(context, id),
    onRequestTap: (id) => showRequestSheet(context, vm, id),
  );

  void _showAll(BuildContext context) => showAdminSheet(
    context,
    title: 'Requiere tu atención',
    listenable: vm,
    builder: (sheet) => PendingList(
      vm: vm,
      onOpen: (kind) {
        Navigator.of(sheet).pop();
        onOpen(kind);
      },
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final status = _StatusCard(vm: vm, onOpenInbox: onOpenInbox);
      if (constraints.maxWidth < 840) {
        return TripLayout(
          map: _map,
          status: status,
          emergency: const SizedBox.shrink(),
          sheet: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              _PendingTitle(count: vm.pendingCount),
              PendingList(vm: vm, onOpen: onOpen, limit: _visibleRows),
              if (vm.pending.length > _visibleRows)
                AppButton(
                  label: 'Ver todos los pendientes',
                  secondary: true,
                  height: 48,
                  onPressed: () => _showAll(context),
                ),
            ],
          ),
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 400,
            child: ColoredBox(
              color: context.palette.surface,
              child: SafeArea(
                right: false,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    _PendingTitle(count: vm.pendingCount),
                    const SizedBox(height: 10),
                    PendingList(vm: vm, onOpen: onOpen),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _map(context, EdgeInsets.zero)),
                SafeArea(
                  child: Container(
                    alignment: Alignment.topLeft,
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: status,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class _PendingTitle extends StatelessWidget {
  const _PendingTitle({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      Flexible(
        child: Text(
          'Requiere tu atención',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: context.palette.textPrimary,
          ),
        ),
      ),
      if (count > 0) Badge.count(count: count, largeSize: 20),
    ],
  );
}

/// Cuántos hay ahora mismo, con los filtros del mapa y la campana.
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.vm, required this.onOpenInbox});

  final AdminHomeViewModel vm;
  final VoidCallback onOpenInbox;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final unread =
        vm.countOf(PendingKind.reports) +
        vm.messages +
        vm.countOf(PendingKind.suggestions);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 8),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.borderSubtle),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Ahora en Ocaña',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Reportes, mensajes y sugerencias',
                onPressed: onOpenInbox,
                icon: Badge.count(
                  count: unread,
                  isLabelVisible: unread > 0,
                  child: Icon(
                    Icons.notifications_rounded,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          // Material propio: los chips pintan su fondo sobre él.
          Material(
            type: MaterialType.transparency,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  for (final (filter, text) in [
                    (
                      MapFilter.all,
                      'Todos '
                          '${vm.requests.length + vm.freeCount + vm.onTripCount}',
                    ),
                    (MapFilter.requests, 'Solicitudes ${vm.requests.length}'),
                    (MapFilter.free, 'Libres ${vm.freeCount}'),
                    (MapFilter.onTrip, 'En viaje ${vm.onTripCount}'),
                  ])
                    ChipSeleccion(
                      texto: text,
                      seleccionado: vm.filter == filter,
                      onSeleccionar: () => vm.setFilter(filter),
                    ),
                ],
              ),
            ),
          ),
          if (vm.tripsFailed)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 10, bottom: 4),
              child: Text(
                'No se pudieron leer los viajes. Se intenta de nuevo solo.',
                style: TextStyle(fontSize: 13, color: palette.errorText),
              ),
            ),
        ],
      ),
    );
  }
}
