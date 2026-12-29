import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/utils/colombia_time.dart';

import 'movement_detail_sheet.dart';

String movementTitle(WalletMovementType type) => switch (type) {
  WalletMovementType.commission => 'Comisión de carrera',
  WalletMovementType.firstTrip => 'Primera carrera',
  WalletMovementType.recharge => 'Abono',
  WalletMovementType.bonus => 'Bono',
  WalletMovementType.freeTripCredit => 'Carrera gratis de un cliente',
  WalletMovementType.adjustment => 'Ajuste',
  WalletMovementType.other => 'Movimiento',
};

/// "+$10.000", "-$1.050", "En revisión" o "Revisado". [reviewOpen]: el
/// servidor no quita la marca del movimiento al resolverlo; lo dice
/// `DriverStatus.pendingReview`.
String movementAmountText(WalletMovement m, {required bool reviewOpen}) {
  if (m.underReview) return reviewOpen ? 'En revisión' : 'Revisado';
  if (m.amount > 0) return '+${pesos(m.amount)}';
  if (m.amount < 0) return '-${pesos(-m.amount)}';
  return pesos(0);
}

Color movementAmountColor(BuildContext context, WalletMovement m) =>
    m.amount > 0 && !m.underReview
    ? context.palette.successText
    : context.palette.textPrimary;

/// Un movimiento del saldo. Cada comisión va ligada a su carrera: así se lee
/// como el cobro de un servicio, no como contenido de la app. Lo demás sale en
/// el detalle, que se abre al tocarlo.
class WalletMovementTile extends StatelessWidget {
  const WalletMovementTile({
    super.key,
    required this.movement,
    required this.recharges,
    required this.reviewOpen,
    this.showDay = true,
  });

  final WalletMovement movement;

  /// Donde se busca el pago de un abono, para el detalle.
  final List<Recharge> recharges;
  final bool reviewOpen;

  /// `false` si el día ya va de título de la lista.
  final bool showDay;

  String get _title {
    final fare = movement.tripFare;
    final of = fare == null ? '' : ' de ${pesos(fare)}';
    return switch (movement.type) {
      WalletMovementType.commission => 'Carrera$of',
      WalletMovementType.firstTrip => 'Primera carrera$of',
      final type => movementTitle(type),
    };
  }

  String get _date {
    final at = movement.createdAt;
    if (at == null) return '';
    return showDay ? movementDateText(at) : hourText(colombiaTime(at));
  }

  IconData get _icon => switch (movement.type) {
    WalletMovementType.commission ||
    WalletMovementType.firstTrip ||
    WalletMovementType.freeTripCredit => Icons.directions_car_rounded,
    WalletMovementType.recharge ||
    WalletMovementType.bonus => Icons.add_rounded,
    WalletMovementType.adjustment ||
    WalletMovementType.other => Icons.tune_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final after = movement.balanceAfter;
    final date = _date;
    final color = movementAmountColor(context, movement);
    final detail = TextStyle(fontSize: 13.5, color: palette.textSecondary);
    return InkWell(
      onTap: () => showMovementDetail(
        context,
        movement,
        reviewOpen: reviewOpen,
        // `null` si es de los que ya no se descargan.
        recharge: recharges
            .where((r) => r.reference == movement.reference)
            .firstOrNull,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          spacing: 12,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: palette.grey100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_icon, size: 21, color: color),
            ),
            Expanded(
              // Con letra grande el valor baja a otra línea.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 2,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (date.isNotEmpty) Text(date, style: detail),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        movementAmountText(movement, reviewOpen: reviewOpen),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                      if (after != null && !movement.underReview)
                        Text('Saldo ${pesos(after)}', style: detail),
                    ],
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: palette.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
