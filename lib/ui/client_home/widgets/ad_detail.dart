import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/utils/contact_links.dart';

/// Ventana con el detalle de un anuncio del carrusel: imagen, título,
/// texto y los botones para escribirle al negocio por WhatsApp o ver su
/// Instagram ([open] los abre). Se cierra con la X de abajo o tocando afuera.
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

  static const _instagramGradient = LinearGradient(
    colors: [Color(0xFFF58529), Color(0xFFDD2A7B), Color(0xFF8134AF)],
  );

  Future<void> _open(BuildContext context, Uri? link, String app) async {
    if (!await open(link) && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo abrir $app.')));
    }
  }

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
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: palette.surface,
                    elevation: 12,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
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
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (ad.title.isNotEmpty)
                                Text(
                                  ad.title,
                                  style: TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w900,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              if (ad.detail.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  ad.detail,
                                  style: TextStyle(
                                    fontSize: 15,
                                    height: 1.45,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                              if (whatsapp != null) ...[
                                const SizedBox(height: 18),
                                SizedBox(
                                  height: 54,
                                  child: FilledButton.icon(
                                    style: whatsAppButtonStyle,
                                    onPressed: () =>
                                        _open(context, whatsapp, 'WhatsApp'),
                                    icon: const Icon(Icons.chat_rounded),
                                    label: const Text('Escribir por WhatsApp'),
                                  ),
                                ),
                              ],
                              if (instagram != null) ...[
                                const SizedBox(height: 10),
                                _InstagramButton(
                                  onTap: () =>
                                      _open(context, instagram, 'Instagram'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    elevation: 6,
                    child: IconButton(
                      tooltip: 'Cerrar',
                      constraints: const BoxConstraints.tightFor(
                        width: 52,
                        height: 52,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColores.ink900,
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

/// Instagram conserva su degradado, como Google y Apple sus colores.
class _InstagramButton extends StatelessWidget {
  const _InstagramButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AdDetail._instagramGradient,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.camera_alt_rounded, color: Colors.white),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Ver en Instagram',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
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
