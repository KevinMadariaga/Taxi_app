import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';

/// Solicitudes cercanas, flotando sobre el mapa.
class IncomingRequestsList extends StatelessWidget {
  const IncomingRequestsList({
    super.key,
    required this.requests,
    required this.onTap,
  });

  final List<OpenTripRequest> requests;
  final ValueChanged<OpenTripRequest> onTap;

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
          decoration: BoxDecoration(
            color: AppColores.error,
            borderRadius: BorderRadius.circular(20.r),
            boxShadow: const [
              BoxShadow(
                color: AppColores.borderSubtle,
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: const Text(
            'Solicitud pendiente',
            style: TextStyle(
              color: AppColores.textWhite,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SizedBox(height: 8.h),
        // Con tope, para no tapar todo el mapa.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.45,
          ),
          child: SingleChildScrollView(
            child: Column(
              spacing: 8,
              children: [
                for (final request in requests)
                  _RequestCard(
                    key: ValueKey(request.id),
                    request: request,
                    onTap: () => onTap(request),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({super.key, required this.request, required this.onTap});

  final OpenTripRequest request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = context.palette.textPrimary;
    final distance = request.distanceKm;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2, right: 8),
                child: Icon(
                  Icons.location_on,
                  size: 18,
                  color: AppColores.error,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recoger en',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      request.pickupAddress ?? 'Ubicación del cliente',
                      style: TextStyle(fontSize: 14, color: color),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Distancia',
                    style: TextStyle(
                      fontSize: 13,
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    distance == null ? '—' : '${(distance * 1000).round()} m',
                    style: TextStyle(color: color, fontSize: 14),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
