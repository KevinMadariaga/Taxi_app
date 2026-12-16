import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/modelos/contacto_emergencia.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/safety_view_model.dart';

/// Seguridad, la misma para cliente y conductor.
class SafetyScreen extends StatefulWidget {
  const SafetyScreen({super.key, required this.isDriver});

  final bool isDriver;

  @override
  State<SafetyScreen> createState() => _SafetyScreenState();
}

class _SafetyScreenState extends State<SafetyScreen> {
  late final _vm = SafetyViewModel(auth: context.read(), users: context.read());

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _openContacts() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _ContactsSheet(viewModel: _vm),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Seguridad'),
    body: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const EncabezadoIcono(
                icono: Icons.shield_outlined,
                titulo: 'Viaja con tranquilidad',
                descripcion:
                    'Ten a mano a quién avisar y cómo pedir ayuda si algo no '
                    'va bien en un viaje.',
              ),
              const SizedBox(height: 24),
              SeccionAgrupada(
                titulo: 'Tu red de apoyo',
                children: [
                  ListenableBuilder(
                    listenable: _vm,
                    builder: (context, _) => _contactsRow(),
                  ),
                  FilaOpcion(
                    icono: Icons.support_agent_rounded,
                    titulo: 'Soporte de seguridad',
                    subtitulo: 'Reporta un incidente por el chat',
                    onTap: () => Navigator.of(context).pushNamed(
                      RutasApp.soporteChat,
                      arguments: {
                        'userType': widget.isDriver ? 'conductor' : 'cliente',
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const SeccionAgrupada(
                titulo: 'En una emergencia',
                children: [
                  FilaDato(
                    icono: Icons.local_police_outlined,
                    etiqueta: 'Línea nacional de emergencias',
                    valor: '123',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _contactsRow() {
    final count = _vm.contacts?.length;
    final failed = count == null && _vm.load.error;
    return FilaOpcion(
      icono: Icons.contact_phone_outlined,
      titulo: 'Contactos de emergencia',
      subtitulo: switch (count) {
        null when failed => 'No se pudieron cargar. Toca para reintentar',
        null => 'Cargando…',
        0 => 'Agrega personas de confianza',
        _ => '$count de ${SafetyViewModel.maxContacts} contactos agregados',
      },
      destacado: count == 0,
      onTap: failed
          ? _vm.load.execute
          : count == null
          ? null
          : _openContacts,
    );
  }
}

class _ContactsSheet extends StatefulWidget {
  const _ContactsSheet({required this.viewModel});

  final SafetyViewModel viewModel;

  @override
  State<_ContactsSheet> createState() => _ContactsSheetState();
}

class _ContactsSheetState extends State<_ContactsSheet> {
  SafetyViewModel get _vm => widget.viewModel;

  Future<void> _add() async {
    final contact = await showDialog<ContactoEmergencia>(
      context: context,
      builder: (_) => _NewContactDialog(
        takenPhones: {for (final c in _vm.contacts!) c.telefono},
      ),
    );
    if (contact != null) await _save([..._vm.contacts!, contact]);
  }

  Future<void> _remove(int index) => _save([..._vm.contacts!]..removeAt(index));

  Future<void> _save(List<ContactoEmergencia> contacts) async {
    await _vm.save.execute(contacts);
    if (!mounted || !_vm.save.error) return;
    // La hoja tapa los avisos de abajo.
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('No se pudo guardar', textAlign: TextAlign.center),
        content: const Text(
          'Revisa tu conexión e inténtalo de nuevo.',
          textAlign: TextAlign.center,
        ),
        actions: [
          AppButton(
            label: 'Entendido',
            height: 48,
            onPressed: () => Navigator.of(dialog).pop(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _vm, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final contacts = _vm.contacts!;
    final busy = _vm.save.running;
    final palette = context.palette;
    final full = contacts.length >= SafetyViewModel.maxContacts;
    return SafeArea(
      // Todo se desplaza: con letra grande o el teclado abierto no cabe.
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Contactos de emergencia',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Personas de confianza a las que avisar si algo pasa '
              'durante un viaje. Hasta 5.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            if (contacts.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 22),
                decoration: BoxDecoration(
                  color: palette.grey100,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.group_add_outlined,
                      size: 34,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Aún no tienes contactos agregados.',
                      style: TextStyle(color: palette.textSecondary),
                    ),
                  ],
                ),
              )
            else
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.borderSubtle),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < contacts.length; i++)
                      ListTile(
                        visualDensity: VisualDensity.compact,
                        leading: CircleAvatar(
                          backgroundColor: AppColores.primary.withValues(
                            alpha: 0.18,
                          ),
                          foregroundColor: acentoMarca(context),
                          child: Text(
                            contacts[i].nombre.isEmpty
                                ? '?'
                                : contacts[i].nombre[0].toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        title: Text(
                          contacts[i].nombre.isEmpty
                              ? 'Sin nombre'
                              : contacts[i].nombre,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          contacts[i].telefonoLegible,
                          style: TextStyle(color: palette.textSecondary),
                        ),
                        trailing: IconButton(
                          tooltip: 'Quitar contacto',
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColores.error,
                          ),
                          onPressed: busy ? null : () => _remove(i),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            AppButton(
              label: full
                  ? 'Llegaste al máximo (5/5)'
                  : 'Agregar contacto (${contacts.length}/5)',
              leading: Icons.person_add_alt_1_rounded,
              loading: busy,
              onPressed: full ? null : _add,
            ),
          ],
        ),
      ),
    );
  }
}

/// Formulario de un contacto nuevo: nombre y número por separado, validados
/// antes de devolver el resultado.
class _NewContactDialog extends StatefulWidget {
  const _NewContactDialog({required this.takenPhones});

  final Set<String> takenPhones;

  @override
  State<_NewContactDialog> createState() => _NewContactDialogState();
}

class _NewContactDialogState extends State<_NewContactDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      ContactoEmergencia(
        nombre: _name.text.trim(),
        telefono: ContactoEmergencia.normalizarTelefono(_phone.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      backgroundColor: context.palette.surface,
      title: const Text('Nuevo contacto', textAlign: TextAlign.center),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                hintText: 'Ej. Mamá, Juan Pérez',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: ContactoEmergencia.validarNombre,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(
                  ContactoEmergencia.digitosTelefono,
                ),
              ],
              decoration: const InputDecoration(
                labelText: 'Número de celular',
                hintText: '3001234567',
                prefixText: '+57 ',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (v) {
                final error = ContactoEmergencia.validarTelefono(v);
                if (error != null) return error;
                final t = ContactoEmergencia.normalizarTelefono(v ?? '');
                if (widget.takenPhones.contains(t)) {
                  return 'Ese número ya está en tus contactos';
                }
                return null;
              },
              onFieldSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        DialogActions(
          action: 'Guardar',
          onCancel: () => Navigator.of(context).pop(),
          onAction: _save,
        ),
      ],
    );
  }
}
