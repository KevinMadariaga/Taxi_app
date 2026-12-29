import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/utils/contact_links.dart';
import 'package:taxi_app/widgets/MapaGoogle.dart';

/// Ventana con el detalle de un anuncio: la imagen, el nombre, el texto, el
/// mapa del negocio y sus redes ([open] abre los enlaces). Se cierra con la X
/// o tocando afuera.
Future<void> showAdDetail(
  BuildContext context,
  Ad ad, {
  required Future<bool> Function(Uri? link) open,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar anuncio',
    barrierColor: Colors.black.withValues(alpha: 0.7),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (_, _, _) => AdDetail(ad: ad, open: open),
    transitionBuilder: (context, a, _, child) {
      if (MediaQuery.of(context).disableAnimations) return child;
      return FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween(
            begin: 0.92,
            end: 1.0,
          ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      );
    },
  );
}

class AdDetail extends StatelessWidget {
  const AdDetail({super.key, required this.ad, required this.open});

  final Ad ad;
  final Future<bool> Function(Uri? link) open;

  Future<void> _open(BuildContext context, Uri? link, String app) async {
    if (!await open(link) && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo abrir $app.')));
    }
  }

  void _openMap(BuildContext context, AdPlace place) => _open(
    context,
    Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '${place.position.latitude},${place.position.longitude}',
    }),
    'el mapa',
  );

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final whatsapp = whatsAppLink(
      ad.whatsapp,
      message: 'Hola, vi su anuncio en Ride.',
    );
    final instagram = instagramLink(ad.instagram);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Material(
              color: palette.surface,
              elevation: 12,
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                children: [
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: adAspectRatio,
                          child: CachedNetworkImage(
                            imageUrl: ad.imageUrl,
                            fit: BoxFit.cover,
                            placeholder: (_, _) =>
                                ColoredBox(color: palette.grey100),
                            errorWidget: (_, _, _) =>
                                ColoredBox(color: palette.grey100),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 14,
                            children: [
                              if (ad.title.isNotEmpty)
                                Text(
                                  ad.title,
                                  style: TextStyle(
                                    fontSize: 22,
                                    height: 1.2,
                                    fontWeight: FontWeight.w800,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              if (ad.detail.isNotEmpty)
                                Text(
                                  ad.detail,
                                  style: TextStyle(
                                    fontSize: 15,
                                    height: 1.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              if (ad.place case final place?)
                                _PlaceMap(
                                  place: place,
                                  onTap: () => _openMap(context, place),
                                ),
                              if (whatsapp != null || instagram != null) ...[
                                Text(
                                  'Redes',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  spacing: 20,
                                  children: [
                                    if (whatsapp != null)
                                      _SocialButton(
                                        tooltip: 'WhatsApp',
                                        asset: 'assets/img/whatsapp.png',
                                        onTap: () => _open(
                                          context,
                                          whatsapp,
                                          'WhatsApp',
                                        ),
                                      ),
                                    if (instagram != null)
                                      _SocialButton(
                                        tooltip: 'Instagram',
                                        asset: 'assets/img/instagram.png',
                                        onTap: () => _open(
                                          context,
                                          instagram,
                                          'Instagram',
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      elevation: 4,
                      child: IconButton(
                        tooltip: 'Cerrar',
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColores.ink900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Logo de una red como botón.
class _SocialButton extends StatelessWidget {
  const _SocialButton({
    required this.tooltip,
    required this.asset,
    required this.onTap,
  });

  final String tooltip;
  final String asset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white,
      elevation: 2,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink.image(image: AssetImage(asset), width: 58, height: 58),
      ),
    ),
  );
}

/// El negocio en el mapa, quieto: al tocarlo se abre en la app de mapas.
class _PlaceMap extends StatelessWidget {
  const _PlaceMap({required this.place, required this.onTap});

  final AdPlace place;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final target = LatLng(place.position.latitude, place.position.longitude);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            children: [
              Semantics(
                button: true,
                label: 'Abrir la ubicación en el mapa',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: SizedBox(
                    height: 150,
                    child: AbsorbPointer(
                      child: Mapagoogle(
                        initialTarget: target,
                        initialZoom: 16,
                        markers: {
                          Marker(
                            markerId: const MarkerId('negocio'),
                            position: target,
                          ),
                        },
                        myLocationEnabled: false,
                        myLocationButtonEnabled: false,
                        zoomControlsEnabled: false,
                        mapToolbarEnabled: false,
                        compassEnabled: false,
                        autoAdjustPaddingForSystemUI: false,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 10,
                bottom: 10,
                child: FilledButton(
                  onPressed: onTap,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  child: const Text('Cómo llegar'),
                ),
              ),
            ],
          ),
        ),
        if (place.address.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              place.address,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.palette.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}
