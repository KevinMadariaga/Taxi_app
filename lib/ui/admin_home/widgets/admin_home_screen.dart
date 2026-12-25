import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/admin_identity/widgets/admin_identity_list_view.dart';
import 'package:taxi_app/ui/admin_inbox/widgets/admin_inbox_screen.dart';
import 'package:taxi_app/ui/admin_home/view_models/admin_home_view_model.dart';
import 'package:taxi_app/ui/admin_users/widgets/admin_users_view.dart';

import 'admin_live_view.dart';
import 'admin_more_view.dart';
import 'admin_navigation.dart';
import 'pending_list.dart';

/// Panel del administrador: barra inferior en teléfono y riel al lado en
/// pantallas anchas.
class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  static const _home = 0;
  static const _reviews = 1;
  static const _users = 2;
  static const _messages = 3;

  static const _sections = [
    (Icons.map_outlined, Icons.map_rounded, 'Inicio'),
    (Icons.verified_user_outlined, Icons.verified_user_rounded, 'Por validar'),
    (Icons.people_outline_rounded, Icons.people_rounded, 'Usuarios'),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Mensajes'),
    (Icons.more_horiz_rounded, Icons.more_horiz_rounded, 'Más'),
  ];

  late final _vm = AdminHomeViewModel(
    auth: context.read(),
    users: context.read(),
    presence: context.read(),
    trips: context.read(),
    inbox: context.read(),
    identity: context.read(),
    wallet: context.read(),
    status: context.read(),
  );
  late final AppLifecycleListener _lifecycle;

  int _section = _home;

  /// Desde el inicio, "Por validar" abre en la pestaña que se tocó: otra
  /// clave la crea de nuevo.
  int _reviewsKey = 0;
  bool _reviewClients = false;

  /// Cada sección se crea al abrirla y después conserva su lugar.
  final _opened = {_home};

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: () => _vm.isActive = false,
      onResume: () => _vm.isActive = true,
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _vm.dispose();
    super.dispose();
  }

  void _select(int section) {
    if (section == _sections.length - 1) unawaited(_vm.loadAlerts());
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _section = section;
      _opened.add(section);
    });
  }

  void _openReviews({required bool clients}) {
    _reviewsKey++;
    _reviewClients = clients;
    _select(_reviews);
  }

  void _open(PendingKind kind) {
    switch (kind) {
      case PendingKind.waitingTrips:
        showWaitingTrips(context, _vm);
      case PendingKind.drivers || PendingKind.clients:
        _openReviews(clients: kind == PendingKind.clients);
      case PendingKind.payments || PendingKind.charges:
        final payments = kind == PendingKind.payments;
        final drivers = payments ? _vm.paymentDrivers : _vm.chargeDrivers;
        // Con uno solo, directo a su ficha.
        drivers.length == 1
            ? AdminNavigation.toDriver(context, drivers.single)
            : showDriversToReview(
                context,
                _vm,
                payments: payments,
                onOpen: (id) => AdminNavigation.toDriver(context, id),
              );
      case PendingKind.reports:
        AdminNavigation.toInbox(context, 0);
      case PendingKind.messages:
        _select(_messages);
      case PendingKind.suggestions:
        AdminNavigation.toInbox(context, 2);
    }
  }

  Widget _page(int section) => switch (section) {
    _home => ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => AdminLiveView(
        vm: _vm,
        onOpen: _open,
        onOpenInbox: () => _select(_messages),
      ),
    ),
    _reviews => AdminIdentityListView(
      key: ValueKey(_reviewsKey),
      showClients: _reviewClients,
    ),
    _users => const AdminUsersView(),
    _messages => const AdminInboxScreen(initialTab: 1),
    _ => AdminMoreView(_vm),
  };

  Widget _icon(int section, {required bool selected}) {
    final (icon, selectedIcon, _) = _sections[section];
    final child = Icon(
      selected ? selectedIcon : icon,
      color: selected ? AppColores.ink900 : context.palette.textSecondary,
    );
    if (section != _messages && section != _reviews) return child;
    return ListenableBuilder(
      listenable: _vm,
      builder: (_, child) {
        final count = section == _reviews ? _vm.reviewCount : _vm.messages;
        return Badge.count(
          count: count,
          isLabelVisible: count > 0,
          child: child,
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final pages = IndexedStack(
      index: _section,
      children: [
        for (var i = 0; i < _sections.length; i++)
          _opened.contains(i) ? _page(i) : const SizedBox.shrink(),
      ],
    );

    // Por el espacio disponible, no por el tipo de dispositivo.
    if (MediaQuery.sizeOf(context).width < 600) {
      return Scaffold(
        backgroundColor: palette.background,
        body: pages,
        // Cinco nombres: en un teléfono angosto la letra grande los cortaría.
        bottomNavigationBar: MediaQuery.withClampedTextScaling(
          maxScaleFactor: math.max(1, MediaQuery.sizeOf(context).width / 330),
          child: NavigationBar(
            selectedIndex: _section,
            onDestinationSelected: _select,
            backgroundColor: palette.surface,
            indicatorColor: AppColores.primary,
            labelTextStyle: WidgetStateProperty.resolveWith((states) {
              final selected = states.contains(WidgetState.selected);
              return TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: selected ? palette.textPrimary : palette.textSecondary,
                overflow: TextOverflow.ellipsis,
              );
            }),
            destinations: [
              for (final (i, (_, _, label)) in _sections.indexed)
                NavigationDestination(
                  icon: _icon(i, selected: false),
                  selectedIcon: _icon(i, selected: true),
                  label: label,
                ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: palette.background,
      body: Row(
        children: [
          SafeArea(
            right: false,
            child: NavigationRail(
              selectedIndex: _section,
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              backgroundColor: palette.surface,
              indicatorColor: AppColores.primary,
              selectedLabelTextStyle: TextStyle(
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
              unselectedLabelTextStyle: TextStyle(color: palette.textSecondary),
              destinations: [
                for (final (i, (_, _, label)) in _sections.indexed)
                  NavigationRailDestination(
                    icon: _icon(i, selected: false),
                    selectedIcon: _icon(i, selected: true),
                    label: Text(label),
                  ),
              ],
            ),
          ),
          VerticalDivider(width: 1, color: palette.borderSubtle),
          Expanded(child: pages),
        ],
      ),
    );
  }
}
