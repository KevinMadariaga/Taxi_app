import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/caracteristicas/calificacion_cliente/presentacion/widgets/calificacion_cliente_badge.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/widgets/preview_solicitud/widgets/comentario_cliente_box.dart';
import 'package:taxi_app/ui/core/widgets/map_button_colors.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';

import 'driver_sheet.dart';
import 'incoming_requests_list.dart';
import 'request_preview_map.dart';

/// Foto del cliente guardada en disco y decodificada al tamaño del círculo.
/// El inicio la baja por adelantado con este mismo proveedor: si cambiara el
/// tamaño en un solo lado, se bajaría dos veces.
ImageProvider clientPhoto(String url) =>
    ResizeImage(CachedNetworkImageProvider(url), width: 192);

/// Solicitud abierta: el recorrido completo arriba y, en la hoja, quién
/// pide, cuánto paga y a dónde va, con "Ofertar" y "Aceptar" a la mano.
///
/// Solo presentación: los datos y las acciones los da `DriverHomeViewModel`.
class RequestPreviewCard extends StatelessWidget {
  const RequestPreviewCard({
    super.key,
    required this.request,
    required this.driver,
    this.isMoto = false,
    this.owesPenalty = false,
    this.pickupRoute = const [],
    this.tripRoute = const [],
    this.isAcceptLoading = false,
    required this.onClose,
    required this.onAccept,
    required this.onCounterOffer,
  });

  final OpenTripRequest request;

  /// `null` mientras el GPS no responde: el mapa muestra solo al cliente.
  final Coordinates? driver;

  /// Trazado por calle hasta la recogida; vacío mientras se calcula.
  final List<Coordinates> pickupRoute;

  /// Trazado de la recogida al destino, para ver el viaje completo.
  final List<Coordinates> tripRoute;

  /// Vehículo del conductor (no el que pide la solicitud).
  final bool isMoto;

  /// Este viaje se le pagará menos por una penalización.
  final bool owesPenalty;

  /// `true` mientras la transacción de aceptar está en curso.
  final bool isAcceptLoading;

  final VoidCallback onClose;
  final VoidCallback onAccept;
  final VoidCallback onCounterOffer;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final comment = ComentarioClienteBox.normalizar(request.comment);
    final destination = request.destinationAddress;
    final distance = request.distanceKm;

    return Scaffold(
      // El teclado de la contraoferta (otra ruta) no debe encoger el mapa.
      resizeToAvoidBottomInset: false,
      backgroundColor: palette.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  // Sigue por debajo de las esquinas redondeadas de la hoja.
                  bottom: -RequestPreviewMap.sheetOverlap,
                  child: RequestPreviewMap(
                    driver: driver,
                    pickup: request.pickup,
                    isMoto: isMoto,
                    pickupRoute: pickupRoute,
                    destination: request.destination,
                    tripRoute: tripRoute,
                  ),
                ),
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 8,
                  left: 16,
                  child: Material(
                    color: mapButtonColors(context).background,
                    shape: const CircleBorder(),
                    elevation: 3,
                    shadowColor: Colors.black45,
                    child: IconButton(
                      tooltip: 'Volver',
                      onPressed: onClose,
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: mapButtonColors(context).foreground,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            // Tope para que el mapa nunca desaparezca: si el contenido no
            // cabe se desplaza, y los botones siguen fijos.
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.62,
            ),
            child: SheetSurface(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(top: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ClientAndFare(request: request),
                          if (owesPenalty) ...[
                            const SizedBox(height: 12),
                            PenaltyNotice(
                              fare: request.myOffer ?? request.fare ?? 0,
                              forDriver: true,
                            ),
                          ],
                          const SizedBox(height: 14),
                          _Stop(
                            asset: 'assets/img/pin_user.png',
                            label: distance == null
                                ? 'Recoger en'
                                : 'Recoger en · a ${distanceLabel(distance)}',
                            address:
                                request.pickupAddress ??
                                'Ubicación del cliente',
                          ),
                          if (destination != null) ...[
                            const SizedBox(height: 10),
                            _Stop(
                              asset: 'assets/img/pin_meta.png',
                              label: 'Llevar a',
                              address: destination,
                            ),
                          ],
                          if (comment != null) ...[
                            const SizedBox(height: 12),
                            ComentarioClienteBox(comentario: comment),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          label: 'Ofertar',
                          secondary: true,
                          height: 60,
                          onPressed: isAcceptLoading ? null : onCounterOffer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AppButton(
                          label: 'Aceptar',
                          height: 60,
                          loading: isAcceptLoading,
                          onPressed: onAccept,
                        ),
                      ),
                    ],
                  ),
                  // La barra de 3 botones de Android ya trae inset y aun así
                  // el botón se veía pegado: siempre se le suma un margen.
                  SizedBox(
                    height:
                        math.max(MediaQuery.viewPaddingOf(context).bottom, 4) +
                        12,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClientAndFare extends StatelessWidget {
  const _ClientAndFare({required this.request});

  final OpenTripRequest request;

  static String _payment(String? method) {
    final text = method?.trim() ?? '';
    if (text.isEmpty) return '';
    return '${text[0].toUpperCase()}${text.substring(1).toLowerCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final photo = request.clientPhotoUrl ?? '';
    final fare = request.fare;
    final offer = request.myOffer;
    final price = offer ?? fare;
    final payment = _payment(request.paymentMethod);
    final secondary = TextStyle(fontSize: 14, color: palette.textSecondary);
    return Row(
      children: [
        CircleAvatar(
          radius: 32,
          backgroundColor: palette.grey200,
          foregroundImage: photo.isEmpty ? null : clientPhoto(photo),
          onForegroundImageError: photo.isEmpty ? null : (_, _) {},
          child: Icon(
            Icons.person_rounded,
            size: 32,
            color: palette.textSecondary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                request.clientName ?? 'Cliente',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              CalificacionClienteBadge(
                clienteId: request.clientId,
                fontSize: 14,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (price != null)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '\$${formatCurrency(price)}',
                    style: TextStyle(
                      fontSize: 28,
                      height: 1.1,
                      fontWeight: FontWeight.w900,
                      color: palette.successText,
                    ),
                  ),
                ),
              if (offer != null)
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Tu oferta'),
                      if (fare != null) ...[
                        const TextSpan(text: ' · '),
                        TextSpan(
                          text: '\$${formatCurrency(fare)}',
                          style: const TextStyle(
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ],
                    ],
                  ),
                  textAlign: TextAlign.end,
                  style: secondary,
                ),
              if (payment.isNotEmpty)
                Text(payment, textAlign: TextAlign.end, style: secondary),
            ],
          ),
        ),
      ],
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({
    required this.asset,
    required this.label,
    required this.address,
  });

  final String asset;
  final String label;
  final String address;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        Image.asset(
          asset,
          width: 30,
          height: 36,
          cacheHeight: 108,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 13, color: palette.textSecondary),
              ),
              Text(
                address,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
