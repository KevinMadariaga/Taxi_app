import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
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
import 'driver_movements_screen.dart';
import 'movement_detail_sheet.dart';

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
        routeSettings: const RouteSettings(
          name: RutasApp.saldoConductorDetalle,
        ),
        builder: (ctx) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
          // Cerrar no paga: es lo mismo que "Esperar".
          title: ClosableTitle(
            'Tienes un pago en proceso',
            onClose: () => Navigator.of(ctx).pop(false),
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
                    low: _vm.lowBalance,
                    firstTripPending: _vm.firstTripPending,
                    coveredFares: _vm.coveredFares,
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
                      onClose: _vm.dismissFailedRecharge,
                    ),
                  _recharges(context),
                  _movements(context),
                  Text(
                    'Cada carrera completada descuenta el '
                    '${DriverStatus.commissionPercent} % de su valor. Para '
                    'aceptar solicitudes necesitas al menos '
                    '${pesos(DriverStatus.minBalance)} de saldo, o la comisión '
                    'de la carrera si es mayor.\nEl cliente te paga '
                    'directamente. Ride no recibe el dinero de las carreras.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: context.palette.textSecondary,
                    ),
                  ),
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
    final children = <Widget>[const _SectionTitle('Abonar a comisiones')];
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
        _quoteGrid(context, quotes, selected),
        // El desglose solo de la elegida, junto al botón (RF-69).
        if (selected != null) ...[
          Column(
            children: [
              AmountRow(
                label: 'Recibes de saldo',
                value: pesos(selected.balance),
              ),
              AmountRow(
                label: 'Costo de transacción',
                value: pesos(selected.fee),
              ),
              Divider(height: 9, color: palette.divider),
              AmountRow(
                label: 'Total a pagar',
                value: pesos(selected.amountToPay),
                strong: true,
              ),
            ],
          ),
          Text(
            'Este abono solo paga la comisión de Ride y no se retira.',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          AppButton(
            label: 'Pagar ${pesos(selected.amountToPay)}',
            leading: Icons.credit_card_rounded,
            loading: _vm.pay.running,
            onPressed: _pay,
          ),
          Text(
            'Pagas con Wompi en tu navegador. Tu saldo se actualiza cuando '
            'Wompi lo confirme.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: palette.textSecondary,
            ),
          ),
        ],
      ]);
    }
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: children,
      ),
    );
  }

  Widget _quoteGrid(
    BuildContext context,
    List<RechargeQuote> quotes,
    RechargeQuote? selected,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      // Con letra grande caben menos por fila.
      final columns = MediaQuery.textScalerOf(context).scale(10) > 12 ? 2 : 3;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final q in quotes)
            SizedBox(
              // Hacia abajo: por un redondeo la última saltaría de fila.
              width: width.floorToDouble(),
              child: _QuoteOption(
                quote: q,
                selected: q.balance == selected?.balance,
                onTap: _vm.pay.running ? null : () => _vm.select(q.balance),
              ),
            ),
        ],
      );
    },
  );

  static const _recentCount = 2;

  Widget _movements(BuildContext context) {
    final palette = context.palette;
    final movements = _vm.movements;
    if (movements != null && movements.isNotEmpty) {
      return MovementsCard(
        vm: _vm,
        movements: movements.take(_recentCount).toList(),
        header: Row(
          children: [
            const Expanded(child: _SectionTitle('Últimos movimientos')),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 48),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(
                    name: RutasApp.saldoConductorDetalle,
                  ),
                  builder: (_) => DriverMovementsScreen(vm: _vm),
                ),
              ),
              child: const Text('Ver todos'),
            ),
          ],
        ),
      );
    }
    final muted = TextStyle(fontSize: 15, color: palette.textSecondary);
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          const _SectionTitle('Últimos movimientos'),
          if (_vm.movementsFailed) ...[
            Text('No pudimos cargar tus movimientos.', style: muted),
            AppButton(
              label: 'Reintentar',
              secondary: true,
              height: 44,
              onPressed: _vm.retry,
            ),
          ] else if (movements == null)
            const Center(child: CircularProgressIndicator())
          else
            Text('Aún no tienes movimientos.', style: muted),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.palette.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: context.palette.borderSubtle),
    ),
    child: child,
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w800,
      color: context.palette.textPrimary,
    ),
  );
}

/// Oscuro en los dos modos: es lo primero que se busca al entrar.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.low,
    required this.firstTripPending,
    required this.coveredFares,
  });

  final int balance;
  final bool low;
  final bool firstTripPending;
  final int coveredFares;

  String get _message {
    if (low) {
      return 'Te faltan ${pesos(DriverStatus.minBalance - balance)} para '
          'aceptar solicitudes. El mínimo es '
          '${pesos(DriverStatus.minBalance)}.';
    }
    if (firstTripPending) return 'Tu primera carrera no paga comisión.';
    return 'Alcanza para ${pesos(coveredFares)} en carreras';
  }

  /// El cuadro es oscuro en los dos modos.
  static final _lowColor = controlColorsFor(Brightness.dark).error;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      decoration: BoxDecoration(
        color: isDark ? AppColores.ink700 : AppColores.ink900,
        borderRadius: BorderRadius.circular(20),
        border: low ? Border.all(color: _lowColor, width: 2) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          const Text(
            'Saldo para comisiones de carreras',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFFC5CAD1),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              pesos(balance),
              style: TextStyle(
                fontSize: 38,
                fontWeight: FontWeight.w800,
                color: low ? _lowColor : Colors.white,
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Icon(
                low
                    ? Icons.warning_amber_rounded
                    : Icons.directions_car_rounded,
                size: 20,
                color: AppColores.primary,
              ),
              Expanded(
                child: Text(
                  _message,
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.35,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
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
    this.onClose,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  /// Con la X.
  final VoidCallback? onClose;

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
          if (onClose != null)
            IconButton(
              tooltip: 'Cerrar',
              onPressed: onClose,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.close_rounded,
                size: 22,
                color: palette.textPrimary,
              ),
            ),
        ],
      ),
    );
  }
}

/// Un abono para elegir: lo que recibe y, debajo, lo que paga (RF-69).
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
    return ChoiceBox(
      selected: selected,
      onTap: onTap,
      minHeight: 60,
      horizontalPadding: 4,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 1,
          children: [
            Text(
              pesos(quote.balance),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : palette.textPrimary,
              ),
            ),
            Text(
              'pagas ${pesos(quote.amountToPay)}',
              style: TextStyle(
                fontSize: 13,
                color: selected
                    ? const Color(0xFFD5D9DF)
                    : palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
