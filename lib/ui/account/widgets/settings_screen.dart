import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/theme_controller.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/settings_view_model.dart';
import 'account_navigation.dart';
import 'account_options.dart';
import 'legal_documents_screen.dart';

/// Ajustes del cliente y del conductor.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.isDriver});

  final bool isDriver;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _vm = SettingsViewModel(session: context.read());

  static String _themeLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'Claro',
    ThemeMode.dark => 'Oscuro',
    ThemeMode.system => 'Sistema',
  };

  Future<void> _pickTheme() async {
    final controller = context.read<ThemeController>();
    final picked = await showDialog<ThemeMode>(
      context: context,
      builder: (_) => _ThemeDialog(current: controller.themeMode),
    );
    if (picked != null) await controller.setThemeMode(picked);
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
    bool danger = false,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title, textAlign: TextAlign.center),
          content: Text(message, textAlign: TextAlign.center),
          actions: [
            DialogActions(
              action: action,
              danger: danger,
              onCancel: () => Navigator.of(dialog).pop(false),
              onAction: () => Navigator.of(dialog).pop(true),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _logout() async {
    final confirmed = await _confirm(
      title: 'Cerrar sesión',
      message: '¿Deseas cerrar sesión en esta cuenta?',
      action: 'Cerrar sesión',
    );
    if (!confirmed || !mounted) return;
    // Navegar ANTES: desmonta las pantallas y cancela sus escuchas de
    // Firestore, que sin sesión fallaban con `permission-denied`.
    Navigator.of(
      context,
      rootNavigator: true,
    ).pushNamedAndRemoveUntil(RutasApp.login, (_) => false);
    await _vm.logout.execute();
  }

  Future<void> _deleteAccount() async {
    final confirmed = await _confirm(
      title: 'Eliminar cuenta',
      message:
          'Vas a iniciar el proceso para eliminar tu cuenta de forma '
          'permanente. ¿Deseas continuar?',
      action: 'Continuar',
      danger: true,
    );
    if (confirmed && mounted) await AccountNavigation.toDeleteAccount(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>().themeMode;
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: appBarNeutra(context, titulo: 'Ajustes'),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              spacing: 12,
              children: [
                AccountGroup([
                  AccountOption(
                    icon: Icons.notifications_none_rounded,
                    title: 'Notificaciones',
                    onTap: () => AccountNavigation.toNotifications(
                      context,
                      isDriver: widget.isDriver,
                    ),
                  ),
                  AccountOption(
                    icon: Icons.dark_mode_outlined,
                    title: 'Apariencia',
                    subtitle: 'Claro, oscuro o según tu dispositivo',
                    value: _themeLabel(theme),
                    onTap: _pickTheme,
                  ),
                ]),
                AccountGroup([
                  AccountOption(
                    icon: Icons.description_outlined,
                    title: 'Documentos legales',
                    subtitle: 'Términos y política de privacidad',
                    onTap: () => AccountNavigation.push<void>(
                      context,
                      const LegalDocumentsScreen(),
                    ),
                  ),
                  // El conductor la tiene en "Datos del conductor".
                  if (!widget.isDriver)
                    AccountOption(
                      icon: Icons.verified_user_outlined,
                      title: 'Autorización de fotos',
                      subtitle: 'Consulta o retira tu validación de identidad',
                      onTap: () => Navigator.of(
                        context,
                      ).pushNamed(RutasApp.validarIdentidad),
                    ),
                ]),
                AccountGroup([
                  AccountOption(
                    icon: Icons.logout_rounded,
                    title: 'Cerrar sesión',
                    onTap: _logout,
                  ),
                  AccountOption(
                    icon: Icons.delete_outline_rounded,
                    title: 'Eliminar cuenta',
                    subtitle: 'Borra tu cuenta y tu perfil de Ride',
                    danger: true,
                    onTap: _deleteAccount,
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Modal de selección de apariencia: Sistema/Claro/Oscuro con `RadioListTile`,
/// devuelve el `ThemeMode` elegido (`null` si se cerró sin elegir).
class _ThemeDialog extends StatelessWidget {
  const _ThemeDialog({required this.current});

  final ThemeMode current;

  static const _options = [
    (ThemeMode.system, 'Sistema', 'Sigue el ajuste del dispositivo'),
    (ThemeMode.light, 'Claro', null),
    (ThemeMode.dark, 'Oscuro', null),
  ];

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: context.palette.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Apariencia',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: context.palette.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            RadioGroup<ThemeMode>(
              groupValue: current,
              onChanged: (value) => Navigator.of(context).pop(value),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (mode, label, detail) in _options)
                    RadioListTile<ThemeMode>(
                      value: mode,
                      activeColor: AppColores.primary,
                      title: Text(label),
                      subtitle: detail == null ? null : Text(detail),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
