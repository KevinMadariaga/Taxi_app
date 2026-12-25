import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/ui/admin_home/widgets/pending_list.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';

typedef SetDisabled = Command1<void, ({ManagedUser user, bool disabled})>;

/// Datos de un cliente, y habilitarlo o deshabilitarlo.
Future<void> showClientSheet(
  BuildContext context,
  SetDisabled setDisabled,
  ManagedUser client,
) => showAdminSheet(
  context,
  title: client.name,
  listenable: setDisabled,
  builder: (sheet) {
    final registered = client.registeredAt;
    final email = client.profile.email;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Center(
          child: PartyAvatar(
            name: client.name,
            photoUrl: client.profile.photoUrl,
            radius: 36,
          ),
        ),
        SeccionAgrupada(
          titulo: 'Contacto',
          children: [
            FilaDato(
              icono: Icons.phone_iphone_rounded,
              etiqueta: 'Celular',
              valor: client.profile.phone.isEmpty ? '—' : client.profile.phone,
            ),
            FilaDato(
              icono: Icons.alternate_email_rounded,
              etiqueta: 'Correo',
              valor: email.isEmpty ? '—' : email,
            ),
            if (registered != null)
              FilaDato(
                icono: Icons.event_rounded,
                etiqueta: 'Se registró',
                valor: dateText(registered),
              ),
          ],
        ),
        if (client.isDisabled)
          AppButton(
            label: 'Habilitar',
            secondary: true,
            height: 48,
            loading: setDisabled.running,
            onPressed: () => _setDisabled(sheet, setDisabled, client, false),
          )
        else
          SizedBox(
            height: 48,
            child: OutlinedButton(
              style: dangerOutlinedStyle(sheet),
              onPressed: setDisabled.running
                  ? null
                  : () => _setDisabled(sheet, setDisabled, client, true),
              child: const Text('Deshabilitar'),
            ),
          ),
      ],
    );
  },
);

Future<void> _setDisabled(
  BuildContext context,
  SetDisabled setDisabled,
  ManagedUser client,
  bool disabled,
) async {
  if (disabled && !await confirmDisable(context, client.name)) return;
  await setDisabled.execute((user: client, disabled: disabled));
  if (!context.mounted) return;
  if (setDisabled.result case Error(:final error)) {
    mostrarAvisoAdvertencia(context, titulo: 'No se guardó', mensaje: '$error');
    return;
  }
  mostrarAvisoExito(
    context,
    titulo: disabled ? 'Usuario deshabilitado' : 'Usuario habilitado',
    mensaje: client.name,
  );
  Navigator.of(context).pop();
}

Future<bool> confirmDisable(BuildContext context, String name) =>
    mostrarConfirmacion(
      context,
      titulo: 'Deshabilitar usuario',
      mensaje:
          '$name no podrá volver a entrar a la app hasta que se habilite de '
          'nuevo.',
      accion: 'Deshabilitar',
      peligro: true,
      icono: Icons.block_rounded,
    );
