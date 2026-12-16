import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';

/// Cuánto se paga, en grande, y con quién se viajó.
class TripSummaryHeader extends StatelessWidget {
  const TripSummaryHeader({
    super.key,
    required this.trip,
    required this.asDriver,
  });

  final Trip trip;
  final bool asDriver;

  static const _avatarRadius = 44.0;
  static const _avatarBorder = 4.0;

  @override
  Widget build(BuildContext context) {
    final person = asDriver ? trip.client : trip.driver;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const muted = Color(0xFFD5D9DE);
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: _avatarRadius),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, _avatarRadius + 28),
          decoration: BoxDecoration(
            color: AppColores.ink900,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(28),
            ),
            // En oscuro el panel es casi del color del fondo.
            border: isDark
                ? const Border(
                    bottom: BorderSide(color: AppColores.primary, width: 2),
                  )
                : null,
          ),
          child: Column(
            children: [
              const FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    Icon(Icons.check_rounded, color: AppColores.primary),
                    Text(
                      'Viaje completado',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColores.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                paymentPhrase(trip.paymentMethod, asDriver: asDriver),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '\$${formatCurrency(trip.fare)}',
                  style: const TextStyle(
                    fontSize: 52,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              if (penaltyNote(trip.fareAdjustment) case final note?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    note,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, color: muted),
                  ),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(_avatarBorder),
          decoration: BoxDecoration(
            color: context.palette.background,
            shape: BoxShape.circle,
          ),
          child: PartyAvatar(
            name: person.name,
            photoUrl: person.photoUrl,
            radius: _avatarRadius,
          ),
        ),
      ],
    );
  }
}

/// "Pagas en efectivo" o, para el conductor, "Cobras en efectivo".
String paymentPhrase(String method, {required bool asDriver}) {
  final value = method.toLowerCase();
  final how = value.contains('efectivo') || value.contains('cash')
      ? 'en efectivo'
      : value.contains('nequi')
      ? 'con Nequi'
      : value.contains('transfer') || value.contains('banco')
      ? 'por transferencia'
      : null;
  if (how == null) return 'Valor del servicio';
  return '${asDriver ? 'Cobras' : 'Pagas'} $how';
}
