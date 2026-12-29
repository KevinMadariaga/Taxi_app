import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/auth_cancelled_exception.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

import '../view_models/delete_account_view_model.dart';

/// Explica qué se borra y pide confirmarlo escribiendo una palabra.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  late final _vm = DeleteAccountViewModel(
    auth: context.read(),
    users: context.read(),
    session: context.read(),
    status: context.read(),
  );
  final _word = TextEditingController();

  @override
  void dispose() {
    _vm.dispose();
    _word.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    FocusScope.of(context).unfocus();
    // Los avisos de después van aquí: esta pantalla ya no existirá.
    final messenger = ScaffoldMessenger.of(context);
    final vm = _vm;
    await vm.deleteProfile.execute();
    if (!mounted) return;
    switch (vm.deleteProfile.result) {
      case Error(error: AuthCancelledException()):
        return;
      case Error(:final error):
        mostrarAvisoAdvertencia(
          context,
          titulo: 'No se pudo eliminar la cuenta',
          mensaje: error is AppException
              ? error.message
              : 'Revisa tu conexión e inténtalo de nuevo.',
        );
        return;
      default:
    }
    Navigator.of(
      context,
      rootNavigator: true,
    ).pushNamedAndRemoveUntil(RutasApp.login, (_) => false);
    if (await vm.finish() is Error) {
      messenger.showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 8),
          content: Text(
            'Tus datos se eliminaron, pero la cuenta sigue activa: vuelve a '
            'iniciar sesión y elimínala de nuevo para cerrarla del todo.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_vm, _vm.deleteProfile]),
    builder: (context, _) {
      final running = _vm.deleteProfile.running;
      return PopScope(
        canPop: !running,
        child: Scaffold(
          backgroundColor: context.palette.background,
          appBar: appBarNeutra(context, titulo: 'Eliminar cuenta'),
          body: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: _form(context, running),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _form(BuildContext context, bool running) {
    final palette = context.palette;
    final title = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      color: palette.textPrimary,
    );
    final detail = TextStyle(
      fontSize: 14,
      height: 1.45,
      color: palette.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Esto no se puede deshacer',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
        if (_vm.balance > 0) ...[
          const SizedBox(height: 16),
          _BalanceWarning(balance: _vm.balance),
        ],
        const SizedBox(height: 16),
        Text('Qué se borra', style: title),
        const SizedBox(height: 4),
        Text(
          'Tu cuenta y tu perfil: nombre, celular, correo, contactos de '
          'emergencia y, si eres conductor, tus vehículos y tu saldo para comisiones. Si '
          'vuelves a entrar, empezarás con una cuenta nueva.',
          style: detail,
        ),
        const SizedBox(height: 16),
        Text('Qué se conserva', style: title),
        const SizedBox(height: 4),
        Text(
          'Los viajes que ya hiciste, con los datos y fotos que tenían, tus '
          'mensajes con soporte, los reportes y las penalizaciones.',
          style: detail,
        ),
        const SizedBox(height: 24),
        Text(
          'Escribe ${DeleteAccountViewModel.confirmWord} para confirmar',
          style: title,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: TextField(
              controller: _word,
              enabled: !running,
              onChanged: (value) => _vm.word = value,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                hintText: DeleteAccountViewModel.confirmWord,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: _vm.accepted,
          onChanged: running ? null : (v) => _vm.accepted = v ?? false,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(
            'Entiendo qué se borra y qué se conserva.',
            style: detail,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 54,
          child: ElevatedButton(
            onPressed: _vm.canDelete && !running ? _delete : null,
            style: dangerButtonStyle,
            child: running
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: controlColors(context).onDisabled,
                    ),
                  )
                : const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Eliminar mi cuenta'),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Si entraste hace rato, te pediremos iniciar sesión otra vez para '
          'confirmar que eres tú.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.4,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Saldo que se pierde al eliminar la cuenta (RF-38).
class _BalanceWarning extends StatelessWidget {
  const _BalanceWarning({required this.balance});

  final int balance;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.dangerText, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            color: palette.dangerText,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  'Pierdes tu saldo para comisiones de ${pesos(balance)}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  'El saldo para comisiones de carreras no se retira ni se '
                  'devuelve. Si eliminas la cuenta, lo pierdes.',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
