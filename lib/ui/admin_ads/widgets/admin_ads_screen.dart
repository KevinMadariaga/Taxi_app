import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/core/widgets/ad_card.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/utils/colombia_time.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';

import '../view_models/admin_ads_view_model.dart';
import 'ad_editor_screen.dart';

/// Anuncios de negocios que rotan en el carrusel del inicio del cliente: el
/// admin los publica (pestaña "Crear"), los edita y los borra.
class AdminAdsScreen extends StatefulWidget {
  const AdminAdsScreen({super.key});

  @override
  State<AdminAdsScreen> createState() => _AdminAdsScreenState();
}

class _AdminAdsScreenState extends State<AdminAdsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  late final _vm = AdminAdsViewModel(ads: context.read());

  @override
  void dispose() {
    _tabs.dispose();
    _vm.dispose();
    super.dispose();
  }

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _edit(Ad ad) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AdEditorScreen(editing: ad)),
    );
    if (saved == true) _notice('Anuncio actualizado.');
  }

  Future<void> _delete(Ad ad) async {
    final ok = await mostrarConfirmacion(
      context,
      titulo: 'Eliminar anuncio',
      mensaje: 'Deja de verse en el inicio.',
      accion: 'Eliminar',
      peligro: true,
    );
    if (!ok) return;
    await _vm.delete.execute(ad);
    switch (_vm.delete.result) {
      case Ok():
        _notice('Anuncio eliminado.');
      case Error(:final error):
        _notice('$error');
      case null:
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(
      context,
      titulo: 'Anuncios del inicio',
      bottom: tabBarNeutra(
        context,
        controller: _tabs,
        tabs: const [
          Tab(icon: Icon(Icons.view_carousel_rounded), text: 'Publicados'),
          Tab(icon: Icon(Icons.add_circle_outline_rounded), text: 'Crear'),
        ],
      ),
    ),
    body: TabBarView(
      controller: _tabs,
      children: [
        ListenableBuilder(listenable: _vm, builder: (context, _) => _list()),
        AdEditorScreen(
          embedded: true,
          onSaved: () {
            _tabs.animateTo(0);
            _notice('Anuncio publicado.');
          },
        ),
      ],
    ),
  );

  Widget _list() {
    final palette = context.palette;
    if (_vm.failed) {
      return SingleChildScrollView(
        child: LoadError(
          title: 'No se pudieron cargar los anuncios',
          loading: false,
          onRetry: _vm.listen,
        ),
      );
    }
    final ads = _vm.ads;
    if (ads == null) return const Center(child: CircularProgressIndicator());
    return LayoutBuilder(
      builder: (context, c) {
        // 1 columna en teléfono, 2 en tablet, 3 en pantallas anchas. La
        // altura sale del ancho real de la tarjeta, así nunca desborda.
        final columns = c.maxWidth < 600
            ? 1
            : c.maxWidth < 1100
            ? 2
            : 3;
        const pad = 16.0, gap = 14.0;
        final width = (c.maxWidth - pad * 2 - gap * (columns - 1)) / columns;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(pad, 12, pad, 16),
              sliver: SliverToBoxAdapter(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Text(
                      'Rotan cada 10 segundos en el inicio. En el de los '
                      'pasajeros, junto a "¿Quieres promocionar tu '
                      'negocio?"; en el de los conductores, en un cuadro '
                      'pequeño bajo su foto. Usa '
                      'imágenes horizontales (por ejemplo 1200×800).',
                      style: TextStyle(
                        color: palette.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (ads.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 14,
                    children: [
                      Text(
                        'Aún no hay anuncios.',
                        style: TextStyle(color: palette.textSecondary),
                      ),
                      AppButton(
                        label: 'Crear anuncio',
                        leading: Icons.add_rounded,
                        expand: false,
                        onPressed: () => _tabs.animateTo(1),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(pad, 0, pad, 24),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: gap,
                    mainAxisSpacing: gap,
                    mainAxisExtent: width / adAspectRatio + 58,
                  ),
                  itemCount: ads.length,
                  itemBuilder: (_, i) => _AdTile(
                    ads[i],
                    now: _vm.now,
                    onEdit: _edit,
                    onDelete: _delete,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AdTile extends StatelessWidget {
  const _AdTile(
    this.ad, {
    required this.now,
    required this.onEdit,
    required this.onDelete,
  });

  final Ad ad;
  final DateTime now;
  final ValueChanged<Ad> onEdit;
  final ValueChanged<Ad> onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final active = ad.isActive(now);
    final expires = ad.expiresAt;
    final when = expires == null
        ? 'Sin vencimiento'
        : active
        ? 'Vence el ${DateFormat('d/M HH:mm').format(colombiaTime(expires))}'
        : 'Vencido: ya no se muestra';
    final who = switch (ad.audience) {
      PromotionAudience.clients => 'Clientes',
      PromotionAudience.drivers => 'Conductores',
      PromotionAudience.everyone => 'Todos',
    };
    final status = '${ad.isTest ? 'Solo prueba' : who} · $when';
    return Card(
      elevation: 0,
      color: palette.surface,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // La celda ya mide 2:1 + la fila: la imagen toma lo que sobre.
          Expanded(
            child: Opacity(
              opacity: active ? 1 : 0.45,
              child: AdCard(
                withDetail: ad.hasDetail,
                onTap: () => onEdit(ad),
                image: CachedNetworkImage(
                  imageUrl: ad.imageUrl,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) =>
                      const Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
            child: Row(
              children: [
                Icon(
                  active ? Icons.schedule_rounded : Icons.timer_off_outlined,
                  size: 18,
                  color: active ? palette.textSecondary : AppColores.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (ad.title.isNotEmpty)
                        Text(
                          ad.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                      Text(
                        status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: ad.title.isEmpty ? 14 : 12,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Editar',
                  onPressed: () => onEdit(ad),
                  icon: const Icon(Icons.edit_rounded),
                ),
                IconButton(
                  tooltip: 'Eliminar',
                  onPressed: () => onDelete(ad),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColores.error,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
