import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/ui/core/widgets/paged_list.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/admin_message_view_model.dart';

/// Marcar uno por uno a quiénes les llega el mensaje.
class MessageRecipientsScreen extends StatefulWidget {
  const MessageRecipientsScreen({super.key, required this.vm});

  final AdminMessageViewModel vm;

  @override
  State<MessageRecipientsScreen> createState() =>
      _MessageRecipientsScreenState();
}

class _MessageRecipientsScreenState extends State<MessageRecipientsScreen> {
  AdminMessageViewModel get _vm => widget.vm;
  late final _search = TextEditingController(text: _vm.query);

  @override
  void initState() {
    super.initState();
    // Avisa a quien ya se está dibujando: después de este cuadro.
    WidgetsBinding.instance.addPostFrameCallback((_) => _vm.openUsers());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Elegir usuarios'),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListenableBuilder(
            listenable: _vm,
            builder: (context, _) => _content(context),
          ),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context) {
    if (_vm.loadUsers.error) {
      return SingleChildScrollView(
        child: LoadError(
          title: 'No se pudieron cargar los usuarios',
          loading: false,
          onRetry: _vm.loadUsers.execute,
        ),
      );
    }
    if (!_vm.usersLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final palette = context.palette;
    final users = _vm.listed;
    final count = _vm.chosenCount;
    return Column(
      children: [
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              TextField(
                controller: _search,
                onChanged: _vm.search,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Nombre, teléfono o placa',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (value, label) in const [
                    (RecipientFilter.all, 'Todos'),
                    (RecipientFilter.clients, 'Clientes'),
                    (RecipientFilter.drivers, 'Conductores'),
                    (RecipientFilter.unfinished, 'Registro sin terminar'),
                  ])
                    ChipSeleccion(
                      texto: label,
                      seleccionado: _vm.filter == value,
                      onSeleccionar: () => _vm.setFilter(value),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (users.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'No hay usuarios con esa búsqueda.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.textSecondary),
                  ),
                )
              else ...[
                AppButton(
                  label: _vm.allListedChosen
                      ? 'Quitar estos ${users.length}'
                      : 'Marcar estos ${users.length}',
                  secondary: true,
                  height: 44,
                  onPressed: _vm.toggleListed,
                ),
                const SizedBox(height: 12),
                PagedList(
                  count: users.length,
                  filter: (_vm.filter, _vm.query),
                  builder: (context, i) {
                    final user = users[i];
                    final chosen = _vm.isChosen(user);
                    return Semantics(
                      checked: chosen,
                      child: ManagedUserTile(
                        name: user.name,
                        photoUrl: user.profile.photoUrl,
                        detail: AdminMessageViewModel.isUnfinished(user)
                            ? 'Registro sin terminar'
                            : [
                                user.isDriver ? 'Conductor' : 'Cliente',
                                user.profile.phone,
                              ].where((t) => t.isNotEmpty).join(' · '),
                        tag: Icon(
                          chosen
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          color: chosen
                              ? AppColores.primary
                              : controlColors(context).border,
                        ),
                        onTap: () => _vm.toggle(user),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        // Con el teclado abierto se oculta; no sube con él.
        if (MediaQuery.viewInsetsOf(context).bottom == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                if (count >= AdminMessageViewModel.maxChosen)
                  Text(
                    'Máximo ${AdminMessageViewModel.maxChosen} por mensaje.',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                AppButton(
                  label: count == 0 ? 'Elige a quién' : 'Listo ($count)',
                  onPressed: count == 0
                      ? null
                      : () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
