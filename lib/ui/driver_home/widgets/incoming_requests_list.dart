import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';

/// `350 m` o `1,8 km`.
String distanceLabel(double km) => km < 1
    ? '${(km * 1000).round()} m'
    : '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

class RequestsTitle extends StatelessWidget {
  const RequestsTitle({super.key, required this.title, this.order});

  final String title;

  /// Cómo va ordenado; `null` con una sola, que no hay nada que explicar.
  final String? order;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        flex: 5,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: context.palette.textPrimary,
            ),
          ),
        ),
      ),
      if (order != null) const SizedBox(width: 12),
      if (order != null)
        Expanded(
          flex: 4,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              order!,
              style: TextStyle(
                fontSize: 14,
                color: context.palette.textSecondary,
              ),
            ),
          ),
        ),
    ],
  );
}

/// Solicitudes cercanas, de la más próxima a la más lejana.
class IncomingRequestsList extends StatelessWidget {
  const IncomingRequestsList({
    super.key,
    required this.requests,
    required this.isNew,
    required this.onTap,
  });

  final List<OpenTripRequest> requests;
  final bool Function(OpenTripRequest request) isNew;
  final ValueChanged<OpenTripRequest> onTap;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final request in requests)
          _RequestCard(
            key: ValueKey(request.id),
            request: request,
            isNew: isNew(request),
            onTap: () => onTap(request),
          ),
      ],
    ),
  );
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    super.key,
    required this.request,
    required this.isNew,
    required this.onTap,
  });

  final OpenTripRequest request;
  final bool isNew;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final distance = request.distanceKm;
    final fare = request.fare;
    final destination = request.destinationAddress;
    return _FadeSlideIn(
      child: Material(
        color: isNew
            ? Color.alphaBlend(
                AppColores.primary.withValues(alpha: 0.12),
                palette.surface,
              )
            : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: isNew
              ? const BorderSide(color: AppColores.primary, width: 2)
              : BorderSide(color: palette.grey300),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          children: [
                            Text(
                              fare == null
                                  ? 'Sin valor'
                                  : '\$${formatCurrency(fare)}',
                              style: TextStyle(
                                fontSize: 24,
                                height: 1.1,
                                fontWeight: FontWeight.w900,
                                color: palette.textPrimary,
                              ),
                            ),
                            if (isNew) ...[
                              const SizedBox(width: 10),
                              const _NewBadge(),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (distance != null)
                      Text(
                        'a ${distanceLabel(distance)}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: palette.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _Place(
                  label: 'De',
                  address: request.pickupAddress ?? 'Ubicación del cliente',
                ),
                if (destination != null)
                  _Place(label: 'A', address: destination),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Entrada de una solicitud recién llegada: sube y aparece, una sola vez.
class _FadeSlideIn extends StatelessWidget {
  const _FadeSlideIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeOutCubic,
    builder: (_, t, child) => Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child),
    ),
    child: child,
  );
}

class _NewBadge extends StatelessWidget {
  const _NewBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: AppColores.primary,
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Text(
      'Nueva',
      style: TextStyle(
        fontSize: 13,
        height: 1.2,
        fontWeight: FontWeight.w800,
        color: AppColores.ink900,
      ),
    ),
  );
}

class _Place extends StatelessWidget {
  const _Place({required this.label, required this.address});

  final String label;
  final String address;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: TextStyle(color: palette.textSecondary),
          ),
          TextSpan(
            text: address,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 15, height: 1.4, color: palette.textPrimary),
    );
  }
}
