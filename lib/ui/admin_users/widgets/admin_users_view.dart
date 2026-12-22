import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/ui/admin_home/widgets/admin_navigation.dart';
import 'package:taxi_app/ui/admin_users/view_models/admin_users_view_model.dart';
import 'package:taxi_app/ui/core/widgets/completed_trips_body.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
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
  Widget build(BuildContext context) {
    final drivers = vm.drivers;
    if (drivers.isEmpty) {
      return const _Empty(
        icon: Icons.local_taxi_outlined,
        title: 'No hay conductores',
        message: 'Aquí aparecen los que se registran como conductor.',
      );
    }
    // Una sola lista: con cientos de conductores solo se crean los que se ven.
    return _UserList(
      count: drivers.length + 1,
      builder: (context, i) => i == 0
          ? Padding(
              padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
              child: Text(
                'Conductores (${drivers.length})',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: context.palette.textPrimary,
                ),
              ),
            )
          : _DriverTile(drivers[i - 1]),
    );
  }
}

class _DriverTile extends StatelessWidget {
  const _DriverTile(this.driver);

  final ManagedUser driver;

  @override
  Widget build(BuildContext context) => _Card(
    child: ManagedUserTile(
      user: driver,
      detail: driver.vehicleText,
      tag: driver.isDisabled
          ? StatusTag('Deshabilitado', color: context.palette.errorText)
          : null,
      onTap: () => AdminNavigation.toDriver(context, driver.id),
    ),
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
    final clients = vm.clients;
    final unfinished = vm.unfinishedClients;
    final note = unfinished == 0
        ? ''
        : ' $unfinished con el registro sin terminar.';
    if (clients.isEmpty) {
      return _Empty(
        icon: Icons.people_outline_rounded,
        title: 'No hay clientes',
        message: 'Aquí aparecen cuando completan su registro con foto.$note',
      );
    }
    final now = vm.now;
    return _UserList(
      count: clients.length + 1,
      builder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
            child: Text(
              '${clients.length == 1 ? '1 cliente' : '${clients.length} clientes'}'
              ' con el registro completo.$note',
              style: TextStyle(
                fontSize: 14,
                color: context.palette.textSecondary,
              ),
            ),
          );
        }
        final client = clients[i - 1];
        return _Card(
          child: ManagedUserTile(
            user: client,
            detail: client.profile.phone,
            tag: client.isDisabled
                ? StatusTag('Deshabilitado', color: context.palette.errorText)
                : client.isNewAt(now)
                ? const StatusTag('Nuevo', color: AppColores.primary)
                : null,
            onTap: () => showClientSheet(context, vm, client),
          ),
        );
      },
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

class _UserList extends StatelessWidget {
  const _UserList({required this.count, required this.builder});

  final int count;
  final IndexedWidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ListView.builder(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
    itemCount: count,
    itemBuilder: builder,
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: context.palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.palette.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: EmptyTrips(icon: icon, title: title, message: message),
  );
}
