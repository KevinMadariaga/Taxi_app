import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

import '../view_models/driver_wallet_view_model.dart';
import 'wallet_movement_tile.dart';

/// "Mis comisiones" del conductor: saldo para comisiones de carreras, recargas con
/// Wompi (en el navegador) y movimientos.
class DriverWalletScreen extends StatefulWidget {
  const DriverWalletScreen({super.key});

  @override
  State<DriverWalletScreen> createState() => _DriverWalletScreenState();
}

class _DriverWalletScreenState extends State<DriverWalletScreen> {
  late final _vm = DriverWalletViewModel(
    auth: context.read(),
    status: context.read(),
    wallet: context.read(),
    externalApps: context.read(),
  );

  @override
  void initState() {
    super.initState();
    _vm.start();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    final pending = _vm.pendingRecharge;
    if (pending != null && !await _confirmAnother(pending)) return;
    await _vm.pay.execute();
    if (!mounted) return;
    if (_vm.pay.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se pudo iniciar el abono',
        mensaje: error is AppException
            ? error.message
            : 'Revisa tu conexión e inténtalo de nuevo.',
      );
    }
  }

  Future<bool> _confirmAnother(Recharge pending) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text(
            'Tienes un pago en proceso',
            textAlign: TextAlign.center,
          ),
          content: Text(
            'Si ya pagaste el abono de ${pesos(pending.balance)}, espera a '
            'que se confirme para no pagar dos veces.',
            textAlign: TextAlign.center,
          ),
          actions: [
            DialogActions(
              cancel: 'Esperar',
              action: 'Pagar otro',
              onCancel: () => Navigator.of(ctx).pop(false),
              onAction: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Mis comisiones'),
    body: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        if (_vm.statusFailed) {
          return Center(
            child: SingleChildScrollView(
              child: LoadError(
                title: 'No pudimos cargar tus comisiones',
                loading: false,
                onRetry: _vm.retry,
              ),
            ),
          );
        }
        final balance = _vm.balance;
        if (balance == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return SingleChildScrollView(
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  _BalanceCard(
                    balance: balance,
                    firstTripPending: _vm.firstTripPending,
                  ),
                  if (_vm.pendingRecharge case final pending?)
                    _Notice(
                      icon: Icons.schedule_rounded,
                      color: AppColores.warning,
                      title: 'Pago en proceso',
                      message:
                          'Tu abono de ${pesos(pending.balance)} se sumará '
                          'cuando Wompi confirme el pago. Si no lo terminaste, '
                          'puedes iniciar otro.',
                    )
                  else if (_vm.failedRecharge != null)
                    _Notice(
                      icon: Icons.error_outline_rounded,
                      color: context.palette.errorText,
                      title: 'El pago no se completó',
                      message:
                          'Tu saldo no cambió. Puedes intentarlo de nuevo.',
                    ),
                  _recharges(context),
                  _movements(context),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _recharges(BuildContext context) {
    final palette = context.palette;
    final quotes = _vm.quotes;
    final selected = _vm.selected;
    final children = <Widget>[_SectionTitle('Abonar a comisiones')];
    if (_vm.loadQuotes.running && quotes.isEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (_vm.loadQuotes.result case Error(:final error)) {
      children.addAll([
        Text(
          error is AppException
              ? error.message
              : 'No se pudieron cargar los abonos. Intenta de nuevo.',
          style: TextStyle(fontSize: 15, color: palette.textSecondary),
        ),
        AppButton(
          label: 'Reintentar',
          secondary: true,
          height: 44,
          onPressed: _vm.loadQuotes.execute,
        ),
      ]);
    } else {
      children.addAll([
        for (final q in quotes)
          _QuoteOption(
            quote: q,
            selected: q.balance == selected?.balance,
            onTap: _vm.pay.running ? null : () => _vm.select(q.balance),
          ),
        // El desglose solo de la elegida, junto al botón (RF-69).
        if (selected != null)
          Text(
            'Abono ${pesos(selected.balance)} + costo de transacción '
            '${pesos(selected.fee)} = ${pesos(selected.amountToPay)}',
            style: TextStyle(fontSize: 14, color: palette.textSecondary),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: AppColores.primary,
            ),
            Expanded(
              child: Text(
                'Este abono solo paga la comisión de Ride y no se retira.',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ],
        ),
        if (selected != null)
          AppButton(
            label: 'Pagar ${pesos(selected.amountToPay)}',
            loading: _vm.pay.running,
            onPressed: _pay,
          ),
        Text(
          'El pago se hace con Wompi en tu navegador. Tu saldo para comisiones se actualiza '
          'cuando Wompi lo confirme.\nEl cliente te paga directamente. Ride no '
          'recibe el dinero de las carreras.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: palette.textSecondary,
          ),
        ),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: children,
    );
  }

  Widget _movements(BuildContext context) {
    final palette = context.palette;
    final movements = _vm.movements;
    final muted = TextStyle(fontSize: 15, color: palette.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle('Historial de comisiones'),
        if (_vm.movementsFailed) ...[
          Text('No pudimos cargar tus movimientos.', style: muted),
          const SizedBox(height: 8),
          AppButton(
            label: 'Reintentar',
            secondary: true,
            height: 44,
            onPressed: _vm.retry,
          ),
        ] else if (movements == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (movements.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Aún no tienes movimientos.', style: muted),
          )
        else
          for (final (i, m) in movements.indexed) ...[
            if (i > 0) Divider(height: 1, color: palette.divider),
            WalletMovementTile(movement: m),
          ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: context.palette.textPrimary,
      ),
    ),
  );
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance, required this.firstTripPending});

  final int balance;
  final bool firstTripPending;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(
            'Saldo para comisiones de carreras',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
          Text(
            pesos(balance),
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Necesitas al menos ${pesos(DriverStatus.minBalance)} de saldo, o '
            'la comisión de la carrera si es mayor, para aceptar solicitudes. '
            'Cada carrera completada descuenta el '
            '${DriverStatus.commissionPercent} % de su valor.'
            '${firstTripPending ? ' Tu primera carrera no paga comisión.' : ''}',
            style: TextStyle(
              fontSize: 14.5,
              height: 1.45,
              color: palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Icon(icon, color: color),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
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

/// Fila de la lista compacta de recargas (RF-69): opción para elegir de alto
/// mínimo 44 y radio 12; la elegida, con los colores del botón principal.
class _QuoteOption extends StatelessWidget {
  const _QuoteOption({
    required this.quote,
    required this.selected,
    required this.onTap,
  });

  final RechargeQuote quote;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = controlColors(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.primary : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? colors.primaryBorder : colors.border,
            width: selected ? 2 : 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                spacing: 12,
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: selected ? AppColores.primary : colors.border,
                  ),
                  Expanded(
                    child: Text(
                      '${pesos(quote.balance)} · pagas '
                      '${pesos(quote.amountToPay)}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: selected ? Colors.white : palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
