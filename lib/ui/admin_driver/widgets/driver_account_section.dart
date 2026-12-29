import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/admin_driver/view_models/admin_driver_view_model.dart';
import 'package:taxi_app/ui/admin_home/widgets/pending_list.dart'
    show showAdminSheet;
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart'
    show StatusTag;
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/fare_field.dart';
import 'package:taxi_app/ui/driver_wallet/widgets/wallet_movement_tile.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

/// Marca de una recarga, como la entiende el administrador.
String flagText(String flag) => switch (flag) {
  'monto_distinto' => 'Monto distinto',
  'segunda_transaccion' => 'Segundo pago',
  'revertida' => 'Revertida',
  'cuenta_eliminada' => 'Cuenta eliminada',
  'aprobada_tarde' => 'Aprobada tarde',
  _ => flag,
};

String rechargeStatusText(RechargeStatus status) => switch (status) {
  RechargeStatus.pending => 'En proceso',
  RechargeStatus.approved => 'Aprobada',
  RechargeStatus.rejected => 'Rechazada',
  RechargeStatus.expired => 'Vencida',
  RechargeStatus.review => 'Por revisar',
};

/// Saldo, si puede recibir y aceptar, movimientos y recargas del conductor,
/// y el ajuste con motivo (spec 001 RF-32, RF-33).
class DriverAccountSection extends StatelessWidget {
  const DriverAccountSection(this.vm, {super.key});

  final AdminDriverViewModel vm;

  /// Los demás, en una hoja.
  static const _shown = 3;

  String get _receiveText {
    final status = vm.status;
    if (vm.canReceive) return 'Sí';
    final pause = status.pausedUntil;
    return 'No · ${[if (status.identity != IdentityState.verified) _identityText(status.identity), if (!status.isActivated) 'registro sin aprobar', if (vm.requiresCard && !status.cardInUse) 'sin tarjeta aprobada', if (status.disabled) 'deshabilitado', if (pause != null && pause.isAfter(vm.now)) 'en pausa'].join(', ')}';
  }

  String get _acceptText {
    final status = vm.status;
    if (!vm.canReceive) return 'No · no puede recibir';
    if (status.firstTripPending) return 'Sí · su primera carrera no paga';
    return vm.canAccept
        ? 'Sí'
        : 'No · tiene menos de ${pesos(DriverStatus.minBalance)}';
  }

  static String _identityText(IdentityState state) => switch (state) {
    IdentityState.unverified => 'identidad sin validar',
    IdentityState.inReview => 'identidad en revisión',
    IdentityState.rejected => 'identidad rechazada',
    IdentityState.blocked => 'identidad bloqueada',
    IdentityState.verified => 'identidad validada',
  };

  Widget _movement(WalletMovement m) => WalletMovementTile(
    movement: m,
    reviewOpen: vm.status.pendingReview,
    recharges: vm.recharges,
  );

  void _showMovements(BuildContext context) => showAdminSheet(
    context,
    title: 'Movimientos',
    listenable: vm,
    builder: (_) =>
        Column(children: [for (final m in vm.movements) _movement(m)]),
  );

  void _showRecharges(BuildContext context) => showAdminSheet(
    context,
    title: 'Recargas',
    listenable: vm,
    builder: (_) =>
        Column(children: [for (final r in vm.recharges) _RechargeTile(r)]),
  );

  @override
  Widget build(BuildContext context) {
    final movements = vm.movements;
    final recharges = vm.recharges;
    // Las listas van fuera de la tarjeta: con la letra grande no caben con
    // su margen en un teléfono pequeño.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        _card(context),
        _ListTitle('Movimientos'),
        if (movements.isEmpty) const _None('Ninguno todavía'),
        for (final m in movements.take(_shown)) _movement(m),
        if (movements.length > _shown)
          FilaOpcion(
            icono: Icons.list_rounded,
            titulo: 'Ver todos (${movements.length})',
            onTap: () => _showMovements(context),
          ),
        _ListTitle('Recargas'),
        if (recharges.isEmpty) const _None('Ninguna todavía'),
        for (final r in recharges.take(_shown)) _RechargeTile(r),
        if (recharges.length > _shown)
          FilaOpcion(
            icono: Icons.list_rounded,
            titulo: 'Ver todas (${recharges.length})',
            onTap: () => _showRecharges(context),
          ),
      ],
    );
  }

  Widget _card(BuildContext context) {
    final palette = context.palette;
    final status = vm.status;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'Saldo',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              if (status.pendingReview)
                const StatusTag('Cobro por revisar', color: AppColores.primary),
            ],
          ),
          Text(
            pesos(status.balance),
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          if (!vm.commissionActive)
            Text(
              'La comisión todavía no rige para este conductor.',
              style: TextStyle(fontSize: 14, color: palette.textSecondary),
            ),
          FilaDato(
            icono: Icons.notifications_active_outlined,
            etiqueta: 'Puede recibir solicitudes',
            valor: _receiveText,
          ),
          FilaDato(
            icono: Icons.check_circle_outline_rounded,
            etiqueta: 'Puede aceptar',
            valor: _acceptText,
          ),
          AppButton(
            label: 'Ajustar saldo',
            leading: Icons.tune_rounded,
            secondary: true,
            height: 48,
            onPressed: vm.isBusy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AdjustBalanceScreen(vm: vm),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ListTitle extends StatelessWidget {
  const _ListTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: context.palette.textPrimary,
      ),
    ),
  );
}

class _None extends StatelessWidget {
  const _None(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      text,
      style: TextStyle(fontSize: 14, color: context.palette.textSecondary),
    ),
  );
}

/// "$10.000 · Aprobada · 21/12/2026" con sus marcas debajo.
class _RechargeTile extends StatelessWidget {
  const _RechargeTile(this.recharge);

  final Recharge recharge;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final at = recharge.createdAt;
    final flagged =
        recharge.status == RechargeStatus.review || recharge.flags.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(
            [
              pesos(recharge.balance),
              rechargeStatusText(recharge.status),
              if (at != null) dateText(at),
            ].join(' · '),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          Text(
            'Pagó ${pesos(recharge.amountToPay)} · ref. ${recharge.reference}',
            style: TextStyle(fontSize: 13.5, color: palette.textSecondary),
          ),
          if (flagged)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final flag in recharge.flags)
                  StatusTag(flagText(flag), color: AppColores.primary),
                if (recharge.flags.isEmpty)
                  const StatusTag('Por revisar', color: AppColores.primary),
              ],
            ),
        ],
      ),
    );
  }
}

/// Sumar o restar saldo con motivo obligatorio. Lo aplica el servidor: el
/// saldo no baja de $0 y queda quién y cuándo.
class AdjustBalanceScreen extends StatefulWidget {
  const AdjustBalanceScreen({super.key, required this.vm});

  final AdminDriverViewModel vm;

  @override
  State<AdjustBalanceScreen> createState() => _AdjustBalanceScreenState();
}

class _AdjustBalanceScreenState extends State<AdjustBalanceScreen> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  final _reasonFocus = FocusNode();

  AdminDriverViewModel get _vm => widget.vm;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    _reasonFocus.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await _vm.adjust.execute();
    if (!mounted) return;
    if (_vm.adjust.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se ajustó',
        mensaje: '$error',
      );
      return;
    }
    final repeated = switch (_vm.adjust.result) {
      Ok(:final value) => value,
      _ => false,
    };
    Navigator.of(context).pop();
    if (repeated) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'Ya estaba aplicado',
        mensaje:
            'Ese ajuste se había hecho antes y no se repitió. Si necesitas '
            'otro igual, hazlo de nuevo.',
      );
      return;
    }
    mostrarAvisoExito(
      context,
      titulo: 'Saldo ajustado',
      mensaje: _vm.driver?.name ?? '',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Ajustar saldo'),
    body: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _form(context),
    ),
    // Con el teclado abierto se continúa con "Siguiente" y "Listo".
    bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
        ? null
        : ListenableBuilder(
            listenable: _vm,
            builder: (context, _) => SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: AppButton(
                      label: 'Aplicar ajuste',
                      loading: _vm.adjust.running,
                      onPressed: _vm.canApplyAdjust && !_vm.adjust.running
                          ? _apply
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
  );

  Widget _form(BuildContext context) {
    final palette = context.palette;
    final title = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      color: palette.textPrimary,
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(
                  '${_vm.driver?.name ?? 'Conductor'} · saldo actual '
                  '${pesos(_vm.status.balance)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: palette.textSecondary),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChipSeleccion(
                      texto: 'Sumar',
                      seleccionado: !_vm.subtract,
                      onSeleccionar: () => _vm.chooseSubtract(false),
                    ),
                    ChipSeleccion(
                      texto: 'Restar',
                      seleccionado: _vm.subtract,
                      onSeleccionar: () => _vm.chooseSubtract(true),
                    ),
                  ],
                ),
                Text(
                  _vm.subtract ? 'Valor a restar' : 'Valor a sumar',
                  textAlign: TextAlign.center,
                  style: title,
                ),
                FareField(
                  controller: _amount,
                  error: null,
                  hint: '5.000',
                  onChanged: () => _vm.writeAdjustAmount(_amount.text),
                  onSubmitted: _reasonFocus.requestFocus,
                ),
                if (_vm.subtract)
                  Text(
                    'El saldo no baja de \$0.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: palette.textSecondary,
                    ),
                  ),
                Text('Motivo', style: title),
                TextField(
                  controller: _reason,
                  focusNode: _reasonFocus,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 200,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: _vm.writeAdjustReason,
                  decoration: const InputDecoration(
                    hintText:
                        'Queda guardado con tu nombre. Ej.: cobro repetido',
                  ),
                ),
                if (_vm.status.pendingReview)
                  CheckboxListTile(
                    value: _vm.resolveReview,
                    onChanged: (v) => _vm.chooseResolveReview(v ?? false),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      'Resolver también el cobro por revisar',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                if (_vm.status.pendingReview && _vm.resolveReview)
                  Text(
                    'Con \$0 se cierra la revisión sin cobrar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: palette.textSecondary,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
