import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

import '../view_models/admin_message_view_model.dart';
import 'message_recipients_screen.dart';

/// "Solo prueba": mostrar un anuncio o una promoción solo a unos usuarios
/// antes de lanzarlo a todos. [testers] `null` = apagado.
class TestersField extends StatelessWidget {
  const TestersField({
    super.key,
    required this.testers,
    required this.onChanged,
    required this.audience,
  });

  /// La lista abre filtrada por el público marcado.
  final PromotionAudience audience;

  final List<String>? testers;
  final ValueChanged<List<String>?>? onChanged;

  Future<void> _choose(BuildContext context) async {
    // Se reutiliza la lista de "Enviar mensaje". Sin `dispose`: puede quedar
    // una carga en curso al volver.
    final picker =
        AdminMessageViewModel(
          promotions: context.read(),
          users: context.read(),
          chosen: testers ?? const [],
        )..setFilter(switch (audience) {
          PromotionAudience.clients => RecipientFilter.clients,
          PromotionAudience.drivers => RecipientFilter.drivers,
          PromotionAudience.everyone => RecipientFilter.all,
        });
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MessageRecipientsScreen(vm: picker),
      ),
    );
    onChanged?.call(picker.chosen);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final count = testers?.length ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          activeThumbColor: AppColores.primary,
          title: Text(
            'Solo prueba',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          subtitle: Text(
            'Solo lo ven los que elijas, si son del público marcado y tienen '
            'la versión nueva.',
            style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
          ),
          value: testers != null,
          onChanged: onChanged == null
              ? null
              : (on) => onChanged!(on ? const [] : null),
        ),
        if (testers != null)
          AppButton(
            label: count == 0
                ? 'Elegir usuarios'
                : 'Usuarios de prueba: $count',
            leading: Icons.group_add_rounded,
            secondary: true,
            height: 44,
            onPressed: onChanged == null ? null : () => _choose(context),
          ),
      ],
    );
  }
}
