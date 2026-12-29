import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/payment_accounts_view_model.dart';
import 'profile_fields.dart';

/// "Datos de cobro" del conductor. Se cierra con `true` si guardó.
class PaymentAccountsScreen extends StatefulWidget {
  const PaymentAccountsScreen({
    super.key,
    required this.userId,
    required this.accounts,
  });

  final String userId;
  final PaymentAccounts accounts;

  @override
  State<PaymentAccountsScreen> createState() => _PaymentAccountsScreenState();
}

class _PaymentAccountsScreenState extends State<PaymentAccountsScreen> {
  late final _vm = PaymentAccountsViewModel(
    userId: widget.userId,
    initial: widget.accounts,
    users: context.read(),
  );
  late final _nequi = TextEditingController(text: widget.accounts.nequi);
  late final _bank = TextEditingController(text: widget.accounts.bank);
  late final _account = TextEditingController(text: widget.accounts.account);

  @override
  void dispose() {
    for (final c in [_nequi, _bank, _account]) {
      c.dispose();
    }
    _vm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final accounts = PaymentAccounts(
      nequi: _nequi.text,
      bank: _bank.text,
      account: _account.text,
    );
    if (!_vm.hasChanges(accounts)) return Navigator.pop(context);
    await _vm.save.execute(accounts);
    if (!mounted) return;
    if (_vm.save.completed) {
      mostrarAvisoExito(
        context,
        titulo: 'Datos de cobro actualizados',
        mensaje: 'Tus cambios quedaron guardados.',
      );
      Navigator.pop(context, true);
    } else if (_vm.save.error) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se pudo guardar',
        mensaje: 'Revisa tu conexión e inténtalo de nuevo.',
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _vm, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final palette = context.palette;
    final busy = _vm.save.running;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: 'Datos de cobro'),
      bottomNavigationBar: BarraAccionInferior(
        texto: 'Guardar cambios',
        icono: Icons.check_rounded,
        cargando: busy,
        onPressed: busy ? null : _save,
      ),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ProfileFieldGroup('Nequi y transferencia', [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                child: Text(
                  'Si el cliente paga por Nequi o transferencia, ve '
                  'este número en los detalles del viaje.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              ProfileField(
                label: 'Nequi',
                controller: _nequi,
                icon: Icons.account_balance_wallet_outlined,
                hint: '300 123 4567',
                maxWidth: 260,
                enabled: !busy,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
              ),
              ProfileField(
                label: 'Banco',
                controller: _bank,
                icon: Icons.account_balance_outlined,
                hint: 'Ej. Bancolombia',
                enabled: !busy,
                textCapitalization: TextCapitalization.words,
                inputFormatters: [LengthLimitingTextInputFormatter(40)],
              ),
              ProfileField(
                label: 'Número de cuenta o llave',
                controller: _account,
                icon: Icons.tag_rounded,
                hint: 'Cuenta, celular o llave',
                maxWidth: 320,
                enabled: !busy,
                action: TextInputAction.done,
                inputFormatters: [LengthLimitingTextInputFormatter(40)],
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
