import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

/// Un movimiento del saldo. Cada comisión va ligada a su carrera: así se lee
/// como el cobro de un servicio, no como contenido de la app.
class WalletMovementTile extends StatelessWidget {
  const WalletMovementTile({super.key, required this.movement});

  final WalletMovement movement;

  String get _date {
    final at = movement.createdAt;
    return at == null ? '' : ' del ${dateText(at)}';
  }

  String get _fare {
    final fare = movement.tripFare;
    return fare == null ? '' : ' · ${pesos(fare)}';
  }

  String get _title {
    final m = movement;
    if (m.underReview) return 'Carrera$_date$_fare';
    return switch (m.type) {
      WalletMovementType.commission =>
        'Carrera$_date$_fare · comisión '
            '${m.percentage ?? DriverStatus.commissionPercent} %',
      WalletMovementType.firstTrip =>
        'Primera carrera$_date$_fare · sin comisión',
      WalletMovementType.recharge => 'Recarga$_date',
      WalletMovementType.bonus => 'Bono$_date',
      WalletMovementType.freeTripCredit => 'Carrera gratis de un cliente$_date',
      WalletMovementType.adjustment => 'Ajuste$_date',
      WalletMovementType.other => 'Movimiento$_date',
    };
  }

  String get _detail {
    final m = movement;
    return [
      ?m.reason,
      if (m.absorbedByRide > 0) 'Ride asumió ${pesos(m.absorbedByRide)}',
      if (m.balanceAfter case final after? when !m.underReview)
        'Saldo: ${pesos(after)}',
    ].join(' · ');
  }

  String get _amount {
    final a = movement.amount;
    if (movement.underReview) return 'En revisión';
    if (a > 0) return '+${pesos(a)}';
    if (a < 0) return '-${pesos(-a)}';
    return pesos(0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final detail = _detail;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  _title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: palette.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            _amount,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: movement.amount > 0 && !movement.underReview
                  ? palette.successText
                  : palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
