import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/core/widgets/ad_card.dart';

import '../ads_carousel_view_model.dart';
import 'ad_detail.dart';

/// Carrusel del inicio: los anuncios vigentes para [audience] y al final
/// [lastCard], si la hay. Sin anuncios queda solo [lastCard], con su tamaño;
/// con anuncios mide [height]. Pasa solo cada [interval]; si la persona lo
/// desliza, el conteo vuelve a empezar.
class AdsCarousel extends StatefulWidget {
  const AdsCarousel({
    super.key,
    this.lastCard,
    this.height,
    this.interval = const Duration(seconds: 10),
    this.audience = PromotionAudience.clients,
    this.compact = false,
  });

  /// Cuadro pequeño (miniatura y nombre), para el inicio del conductor.
  final bool compact;

  /// Quién mira: clientes o conductores.
  final PromotionAudience audience;

  final Widget? lastCard;
  final double? height;
  final Duration interval;

  @override
  State<AdsCarousel> createState() => _AdsCarouselState();
}

class _AdsCarouselState extends State<AdsCarousel> {
  late final _vm = AdsCarouselViewModel(
    ads: context.read(),
    externalApps: context.read(),
    audience: widget.audience,
  );
  final PageController _controller = PageController();
  int _page = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _vm.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(widget.interval, (_) => _advance());
  }

  void _advance() {
    // Vuelve a filtrar en cada vuelta: un anuncio que venció deja de salir.
    setState(() {});
    final total = _vm.active.length + (widget.lastCard == null ? 0 : 1);
    if (total < 2 || !_controller.hasClients) return;
    _controller.animateToPage(
      (_page + 1) % total,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final ads = _vm.active;
        final total = ads.length + (widget.lastCard == null ? 0 : 1);
        if (total == 0) return const SizedBox.shrink();
        if (ads.isEmpty) {
          return widget.lastCard!;
        }
        if (_page >= total) _page = 0;
        return SizedBox(
          height: widget.height,
          child: Stack(
            children: [
              NotificationListener<ScrollStartNotification>(
                onNotification: (n) {
                  if (n.dragDetails != null) _restartTimer();
                  return false;
                },
                child: PageView.builder(
                  controller: _controller,
                  itemCount: total,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) => i < ads.length
                      ? widget.compact
                            ? _AdRow(ads[i], vm: _vm)
                            : _AdImage(ads[i], vm: _vm)
                      : LayoutBuilder(
                          builder: (context, c) => Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: c.maxWidth,
                                child: widget.lastCard,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              if (total > 1 && !widget.compact)
                Positioned(
                  bottom: 10,
                  left: 0,
                  right: 0,
                  child: _Dots(total: total, current: _page),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AdImage extends StatelessWidget {
  const _AdImage(this.ad, {required this.vm});

  final Ad ad;
  final AdsCarouselViewModel vm;

  @override
  Widget build(BuildContext context) {
    return AdCard(
      withDetail: ad.hasDetail,
      onTap: ad.hasDetail
          ? () => showAdDetail(context, ad, open: vm.open)
          : null,
      image: CachedNetworkImage(
        imageUrl: ad.imageUrl,
        fit: BoxFit.cover,
        placeholder: (context, _) => ColoredBox(color: context.palette.grey100),
        errorWidget: (context, _, _) => ColoredBox(
          color: context.palette.grey100,
          child: const Icon(Icons.image_not_supported_outlined),
        ),
      ),
    );
  }
}

class _AdRow extends StatelessWidget {
  const _AdRow(this.ad, {required this.vm});

  final Ad ad;
  final AdsCarouselViewModel vm;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showAdDetail(context, ad, open: vm.open),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: AspectRatio(
                  aspectRatio: adAspectRatio,
                  child: CachedNetworkImage(
                    imageUrl: ad.imageUrl,
                    fit: BoxFit.cover,
                    errorWidget: (context, _, _) => ColoredBox(
                      color: context.palette.grey100,
                      child: const Icon(Icons.image_not_supported_outlined),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  ad.title.isEmpty ? 'Publicidad' : ad.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.total, required this.current});

  final int total;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < total; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == current ? 18 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i == current
                  ? AppColores.ink900
                  : Colors.white.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.black26, width: 0.5),
            ),
          ),
      ],
    );
  }
}
