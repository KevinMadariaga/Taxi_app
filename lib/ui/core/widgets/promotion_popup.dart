import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';

import 'package:taxi_app/domain/models/promotion.dart';

/// Abre la ventana de [promo] en medio de la screen, con una entrada
/// suave (sin animación si el sistema pide reducirlas).
Future<void> showPromotionPopup(BuildContext context, Promotion promo) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar promoción',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) => PromotionPopup(promo: promo),
    transitionBuilder: (context, animation, _, child) {
      if (MediaQuery.of(context).disableAnimations) return child;
      final curve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.88, end: 1.0).animate(curve),
          child: child,
        ),
      );
    },
  );
}

/// Ventana de promoción con estilo propio de Ride: tarjeta oscura con arco
/// arriba, la imagen en un círculo con anillo naranja que sobresale, título
/// y texto centrados, botón píldora naranja, franja "PROMO · RIDE" con el
/// degradado de marca y la X redonda debajo de la tarjeta. La tarjeta es
/// oscura en los dos temas (es una pieza de marca, como un afiche).
class PromotionPopup extends StatelessWidget {
  const PromotionPopup({super.key, required this.promo});

  final Promotion promo;

  static const Color _background = AppColores.ink900;
  static const Color _backgroundTop = AppColores.ink700;
  static const LinearGradient _brandGradient = LinearGradient(
    colors: [AppColores.primary, AppColores.brand500],
  );

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 400,
              maxHeight: screen.height - 48,
            ),
            child: LayoutBuilder(
              builder: (context, c) {
                // El círculo crece con el width pero no se come la tarjeta.
                final diameter = (c.maxWidth * 0.56).clamp(150.0, 220.0);
                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.topCenter,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: diameter * 0.5),
                            child: _Card(
                              promo: promo,
                              width: c.maxWidth,
                              topSpace: diameter * 0.5 + 18,
                            ),
                          ),
                          _Circle(promo: promo, diameter: diameter),
                        ],
                      ),
                      const SizedBox(height: 20),
                      const _CloseButton(),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.promo,
    required this.width,
    required this.topSpace,
  });

  final Promotion promo;
  final double width;
  final double topSpace;

  @override
  Widget build(BuildContext context) {
    // Arco: elipse con el width de la tarjeta, abajo esquinas suaves.
    final shape = BorderRadius.vertical(
      top: Radius.elliptical(width / 2, width * 0.32),
      bottom: const Radius.circular(28),
    );
    return Material(
      color: Colors.transparent,
      elevation: 18,
      shadowColor: AppColores.primary.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(borderRadius: shape),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [PromotionPopup._backgroundTop, PromotionPopup._background],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(24, topSpace, 24, 22),
              child: Column(
                children: [
                  Text(
                    promo.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      height: 1.2,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      gradient: PromotionPopup._brandGradient,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    promo.body,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.45,
                      color: Colors.white.withValues(alpha: 0.86),
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 50,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 34),
                      ),
                      child: const Text(
                        '¡Entendido!',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const _Ribbon(),
          ],
        ),
      ),
    );
  }
}

/// Imagen de la promo en círculo con anillo de marca; sin imagen, el
/// megáfono sobre el degradado.
class _Circle extends StatelessWidget {
  const _Circle({required this.promo, required this.diameter});

  final Promotion promo;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final noImage = Container(
      decoration: const BoxDecoration(gradient: PromotionPopup._brandGradient),
      child: Icon(
        Icons.campaign_rounded,
        size: diameter * 0.45,
        color: AppColores.ink900,
      ),
    );
    return Container(
      width: diameter,
      height: diameter,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: PromotionPopup._brandGradient,
        boxShadow: [
          BoxShadow(
            color: AppColores.primary.withValues(alpha: 0.45),
            blurRadius: 28,
            spreadRadius: 2,
          ),
        ],
      ),
      child: ClipOval(
        child: promo.imageUrl.isEmpty
            ? noImage
            : CachedNetworkImage(
                imageUrl: promo.imageUrl,
                fit: BoxFit.cover,
                placeholder: (_, _) =>
                    const ColoredBox(color: PromotionPopup._backgroundTop),
                errorWidget: (_, _, _) => noImage,
              ),
      ),
    );
  }
}

/// Franja inferior con el degradado de marca, como una cinta de "novedad".
class _Ribbon extends StatelessWidget {
  const _Ribbon();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      alignment: Alignment.center,
      decoration: const BoxDecoration(gradient: PromotionPopup._brandGradient),
      child: ExcludeSemantics(
        child: Text(
          List.filled(8, 'PROMO  ·  RIDE').join('  ·  '),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: const TextStyle(
            fontSize: 10.5,
            letterSpacing: 3,
            fontWeight: FontWeight.w800,
            color: AppColores.ink900,
          ),
        ),
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 6,
      child: IconButton(
        tooltip: 'Cerrar',
        iconSize: 26,
        constraints: const BoxConstraints.tightFor(width: 52, height: 52),
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close_rounded, color: AppColores.ink900),
      ),
    );
  }
}
