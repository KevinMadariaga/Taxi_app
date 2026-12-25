import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/ui/admin_home/widgets/admin_navigation.dart';
import 'package:taxi_app/ui/admin_users/view_models/admin_users_view_model.dart';
import 'package:taxi_app/ui/core/widgets/completed_trips_body.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/ui/core/widgets/paged_list.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'client_sheet.dart';
import 'managed_user_tile.dart';

/// Sección "Usuarios" del panel: conductores y clientes, con buscador.
class AdminUsersView extends StatefulWidget {
  const AdminUsersView({super.key});

  @override
  State<AdminUsersView> createState() => _AdminUsersViewState();
}

class _AdminUsersViewState extends State<AdminUsersView> {
  late final _vm = AdminUsersViewModel(
    users: context.read(),
    auth: context.read(),
    status: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      backgroundColor: context.palette.background,
      appBar: appBarNeutra(
        context,
        titulo: 'Usuarios',
        bottom: tabBarNeutra(
          context,
          tabs: const [
            Tab(text: 'Conductores'),
            Tab(text: 'Clientes'),
          ],
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  onChanged: _vm.search,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Nombre, teléfono o placa',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: _vm,
                  builder: (context, _) => _vm.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _vm.failed
                      ? SingleChildScrollView(
                          child: LoadError(
                            title: 'No se pudieron cargar los usuarios',
                            loading: false,
                            onRetry: _vm.retry,
                          ),
                        )
                      : _ClientsOnOpen(
                          onOpen: _vm.openClients,
                          child: TabBarView(
                            children: [_Drivers(_vm), _Clients(_vm)],
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Drivers extends StatelessWidget {
  const _Drivers(this.vm);

  final AdminUsersViewModel vm;

  @override
  Widget build(BuildContext context) => _UserList(
    vm: vm,
    drivers: true,
    users: vm.drivers,
    empty: const EmptyTrips(
      icon: Icons.local_taxi_outlined,
      title: 'No hay conductores',
      message: 'Aquí aparecen los que se registran como conductor.',
    ),
    detail: (driver) => driver.vehicleText,
    onTap: (driver) => AdminNavigation.toDriver(context, driver.id),
  );
}

class _Clients extends StatelessWidget {
  const _Clients(this.vm);

  final AdminUsersViewModel vm;

  @override
  Widget build(BuildContext context) {
    if (vm.clientsFailed) {
      return SingleChildScrollView(
        child: LoadError(
          title: 'No se pudieron cargar los clientes',
          loading: false,
          onRetry: vm.loadClients.execute,
        ),
      );
    }
    if (vm.clientsLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final unfinished = vm.unfinishedClients;
    final note = unfinished == 0
        ? ''
        : '$unfinished con el registro sin terminar.';
    return _UserList(
      vm: vm,
      drivers: false,
      users: vm.clients,
      note: note,
      empty: const EmptyTrips(
        icon: Icons.people_outline_rounded,
        title: 'No hay clientes',
        message: 'Aquí aparecen cuando completan su registro con foto.',
      ),
      detail: (client) => client.profile.phone,
      onTap: (client) => showClientSheet(context, vm.setDisabled, client),
    );
  }
}

/// Carga los clientes la primera vez que se abre su pestaña.
class _ClientsOnOpen extends StatefulWidget {
  const _ClientsOnOpen({required this.onOpen, required this.child});

  final VoidCallback onOpen;
  final Widget child;

  @override
  State<_ClientsOnOpen> createState() => _ClientsOnOpenState();
}

class _ClientsOnOpenState extends State<_ClientsOnOpen> {
  TabController? _tabs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabs?.removeListener(_check);
    _tabs = DefaultTabController.of(context)..addListener(_check);
    _check();
  }

  void _check() {
    if (_tabs?.index == 1) widget.onOpen();
  }

  @override
  void dispose() {
    _tabs?.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Los filtros y la lista, de 10 en 10.
class _UserList extends StatelessWidget {
  const _UserList({
    required this.vm,
    required this.drivers,
    required this.users,
    required this.empty,
    required this.detail,
    required this.onTap,
    this.note = '',
  });

  final AdminUsersViewModel vm;
  final bool drivers;
  final List<ManagedUser> users;
  final Widget empty;
  final String Function(ManagedUser) detail;
  final ValueChanged<ManagedUser> onTap;
  final String note;

  Widget? _tag(BuildContext context, ManagedUser user) {
    if (user.isDisabled) {
      return StatusTag('Deshabilitado', color: context.palette.errorText);
    }
    if (vm.knowsValidation) {
      final missing = vm.missingOf(user);
      if (missing == null) return const VerifiedTag('Validado');
      if (drivers) {
        return StatusTag(switch (missing) {
          ValidationStep.identity => 'Falta identidad',
          ValidationStep.registration => 'Falta registro',
          ValidationStep.card => 'Falta tarjeta',
        }, color: AppColores.primary);
      }
    }
    if (!drivers && user.isNewAt(vm.now)) {
      return const StatusTag('Nuevo', color: AppColores.primary);
    }
    return vm.knowsValidation ? const StatusTag('Sin validar') : null;
  }

  @override
  Widget build(BuildContext context) {
    final filter = vm.filterOf(drivers: drivers);
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (vm.knowsValidation)
          Wrap(
            spacing: 8,
            children: [
              for (final (value, label) in const [
                (UserFilter.all, 'Todos'),
                (UserFilter.validated, 'Validados'),
                (UserFilter.pending, 'Sin validar'),
              ])
                ChipSeleccion(
                  texto: '$label ${vm.countOf(value, drivers: drivers)}',
                  seleccionado: filter == value,
                  onSeleccionar: () => vm.setFilter(value, drivers: drivers),
                ),
            ],
          ),
        if (note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 6),
            child: Text(
              note,
              style: TextStyle(
                fontSize: 14,
                color: context.palette.textSecondary,
              ),
            ),
          ),
        const SizedBox(height: 10),
        if (users.isEmpty)
          empty
        else
          PagedList(
            count: users.length,
            filter: (filter, vm.query),
            builder: (context, i) {
              final user = users[i];
              return ManagedUserTile(
                name: user.name,
                photoUrl: user.profile.photoUrl,
                detail: detail(user),
                tag: _tag(context, user),
                onTap: () => onTap(user),
              );
            },
          ),
      ],
    );
  }
}
