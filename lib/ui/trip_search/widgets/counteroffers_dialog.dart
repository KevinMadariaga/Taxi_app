import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/trip_search/view_models/trip_search_view_model.dart';

/// Ofertas de los conductores, la más barata primero. Solo pinta: cuándo
/// abrirlo y cerrarlo lo decide la pantalla, con SU context (cerrar con el
/// del diálogo, en plena animación de salida, sacaba también la pantalla).
/// Avisa con [onEmpty] cuando ya no quedan ofertas.
class CounteroffersDialog extends StatelessWidget {
  const CounteroffersDialog({
    super.key,
    required this.vm,
    required this.responding,
    required this.onAccept,
    required this.onReject,
    required this.onEmpty,
  });

  final TripSearchViewModel vm;

  /// Conductores con una respuesta en curso: sus botones no responden.
  final Set<String> responding;
  final ValueChanged<String> onAccept;
  final ValueChanged<String> onReject;
  final VoidCallback onEmpty;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final offers = vm.offers;
        if (offers.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) => onEmpty());
        }
        final busy = vm.acceptOffer.running;
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 40,
          ),
          backgroundColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 480,
              maxHeight: MediaQuery.sizeOf(context).height * 0.72,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                  child: Text(
                    offers.length == 1
                        ? 'Un conductor te ofertó'
                        : '${offers.length} conductores te ofertaron',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Elige la que prefieras según valor y calificación.',
                    style: TextStyle(
                      fontSize: 13,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: offers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final o = offers[i];
                      return _OfferCard(
                        offer: o,
                        busy: busy || responding.contains(o.driverId),
                        onAccept: () => onAccept(o.driverId),
                        onReject: () => onReject(o.driverId),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.busy,
    required this.onAccept,
    required this.onReject,
  });

  final Counteroffer offer;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final photo = offer.driverPhoto;
    final hasPhoto = photo != null && photo.isNotEmpty;
    final plate = offer.plate;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColores.primary, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: palette.grey200,
                backgroundImage: hasPhoto ? NetworkImage(photo) : null,
                child: hasPhoto
                    ? null
                    : Icon(Icons.person, color: palette.textSecondary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      offer.driverName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (plate != null && plate.isNotEmpty)
                      Text(
                        plate,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                    const SizedBox(height: 4),
                    _Stars(rating: offer.rating, count: offer.ratingCount),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '\$${formatCurrency(offer.fare)}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Rechazar',
                  height: 48,
                  secondary: true,
                  onPressed: busy ? null : onReject,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: 'Aceptar',
                  height: 48,
                  onPressed: busy ? null : onAccept,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.rating, required this.count});

  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: palette.textSecondary,
    );
    if (count <= 0 && rating <= 0) return Text('Conductor nuevo', style: style);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 5; i++)
          Icon(
            rating >= i + 1
                ? Icons.star_rounded
                : rating >= i + 0.5
                ? Icons.star_half_rounded
                : Icons.star_outline_rounded,
            size: 15,
            color: AppColores.primary,
          ),
        const SizedBox(width: 4),
        Text('${rating.toStringAsFixed(1)} ($count)', style: style),
      ],
    );
  }
}
