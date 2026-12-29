import 'package:flutter/material.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

import 'wallet_movement_tile.dart';

/// Detalle de un movimiento. [recharge]: el pago del abono, si se encontró.
Future<void> showMovementDetail(
  BuildContext context,
  WalletMovement movement, {
  required bool reviewOpen,
  Recharge? recharge,
}) => showModalBottomSheet<void>(
  context: context,
  routeSettings: const RouteSettings(name: RutasApp.saldoConductorDetalle),
  isScrollControlled: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: 600),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _MovementDetail(
    movement: movement,
    reviewOpen: reviewOpen,
    recharge: recharge,
  ),
);

/// Título centrado con su X, en los modales de "Mis comisiones". El estilo del
/// texto es el de alrededor.
class ClosableTitle extends StatelessWidget {
  const ClosableTitle(this.text, {super.key, required this.onClose});

  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      // Tan ancho como la X, para que el título quede centrado.
      const SizedBox(width: 48),
      Expanded(child: Text(text, textAlign: TextAlign.center)),
      IconButton(
        tooltip: 'Cerrar',
        onPressed: onClose,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(44),
          backgroundColor: context.palette.grey200,
          foregroundColor: context.palette.textPrimary,
        ),
        icon: const Icon(Icons.close_rounded, size: 24),
      ),
    ],
  );
}

class _MovementDetail extends StatelessWidget {
  const _MovementDetail({
    required this.movement,
    required this.reviewOpen,
    this.recharge,
  });

  final WalletMovement movement;
  final bool reviewOpen;
  final Recharge? recharge;

  List<(String, String)> get _rows {
    final m = movement;
    final date = movementDateText(m.createdAt);
    final after = m.balanceAfter;
    final paid = recharge?.amountToPay ?? 0;
    return [
      if (date.isNotEmpty) ('Fecha', date),
      if (m.tripFare case final fare?) ('Valor de la carrera', pesos(fare)),
      // En revisión todavía no se cobró ningún porcentaje.
      if (m.type == WalletMovementType.commission && !m.underReview)
        (
          'Comisión de Ride',
          '${m.percentage ?? DriverStatus.commissionPercent} %',
        ),
      if (m.type == WalletMovementType.firstTrip)
        ('Comisión de Ride', 'Sin comisión'),
      if (m.absorbedByRide > 0) ('Ride asumió', pesos(m.absorbedByRide)),
      if (paid > 0) ...[
        ('Pagaste con Wompi', pesos(paid)),
        ('Costo de transacción', pesos(paid - recharge!.balance)),
      ],
      if (m.reason case final reason? when reason.isNotEmpty)
        ('Motivo', reason),
      if (after != null && !m.underReview) ...[
        ('Saldo antes', pesos(after - m.amount)),
        ('Saldo después', pesos(after)),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        12,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
            child: ClosableTitle(
              movementTitle(movement.type),
              onClose: () => Navigator.of(context).pop(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 8, bottom: 10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                movementAmountText(movement, reviewOpen: reviewOpen),
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  color: movementAmountColor(context, movement),
                ),
              ),
            ),
          ),
          if (movement.underReview)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 8),
              child: Text(
                reviewOpen
                    ? 'Estamos revisando el cobro de esta carrera. Aún no se '
                          'descuenta nada.'
                    : 'Ya revisamos el cobro de esta carrera. Si tu saldo '
                          'cambió, aparece como un ajuste en tus movimientos.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14.5, color: palette.textSecondary),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              children: [
                for (final (i, (label, value)) in _rows.indexed) ...[
                  if (i > 0) Divider(height: 1, color: palette.divider),
                  AmountRow(label: label, value: value, vertical: 12),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Un dato con su valor a la derecha; con letra grande el valor baja.
class AmountRow extends StatelessWidget {
  const AmountRow({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
    this.vertical = 4,
  });

  final String label;
  final String value;
  final bool strong;
  final double vertical;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: vertical),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                color: strong ? palette.textPrimary : palette.textSecondary,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
