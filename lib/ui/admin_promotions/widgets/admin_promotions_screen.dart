import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/ui/core/widgets/promotion_popup.dart';
import 'package:taxi_app/utils/colombia_time.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';

import '../view_models/admin_promotions_view_model.dart';
import 'promotion_editor_screen.dart';

String audienceText(PromotionAudience a) => switch (a) {
  PromotionAudience.clients => 'Clientes',
  PromotionAudience.drivers => 'Conductores',
  PromotionAudience.everyone => 'Todos',
};

IconData audienceIcon(PromotionAudience a) => switch (a) {
  PromotionAudience.clients => Icons.person_rounded,
  PromotionAudience.drivers => Icons.local_taxi_rounded,
  PromotionAudience.everyone => Icons.groups_rounded,
};

String _date(DateTime? date) => date == null
    ? '—'
    : DateFormat('dd/MM/yyyy HH:mm').format(colombiaTime(date));

/// Sección "Promociones" del panel: las enviadas (con su detalle) y la
/// pestaña para crear una nueva.
class AdminPromotionsScreen extends StatefulWidget {
  const AdminPromotionsScreen({super.key});

  @override
  State<AdminPromotionsScreen> createState() => _AdminPromotionsScreenState();
}

class _AdminPromotionsScreenState extends State<AdminPromotionsScreen>
    with SingleTickerProviderStateMixin {
  late final _vm = AdminPromotionsViewModel(promotions: context.read());
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(
      context,
      titulo: 'Promociones',
      bottom: tabBarNeutra(
        context,
        controller: _tabs,
        tabs: const [
          Tab(icon: Icon(Icons.history_rounded), text: 'Enviadas'),
          Tab(icon: Icon(Icons.add_circle_outline_rounded), text: 'Crear'),
        ],
      ),
    ),
    body: TabBarView(
      controller: _tabs,
      children: [
        ListenableBuilder(listenable: _vm, builder: (context, _) => _list()),
        PromotionEditorScreen(embedded: true, onSent: () => _tabs.animateTo(0)),
      ],
    ),
  );

  Widget _list() {
    final palette = context.palette;
    if (_vm.failed) {
      return SingleChildScrollView(
        child: LoadError(
          title: 'No se pudieron cargar las promociones',
          loading: false,
          onRetry: _vm.listen,
        ),
      );
    }
    final list = _vm.promotions;
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            spacing: 12,
            children: [
              Icon(Icons.campaign_outlined, size: 48, color: palette.grey400),
              Text(
                'Aún no has enviado promociones.',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textSecondary),
              ),
              AppButton(
                label: 'Crear promoción',
                leading: Icons.add_rounded,
                expand: false,
                onPressed: () => _tabs.animateTo(1),
              ),
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        // 1 columna en teléfono, 2 en tablet, 3 en pantallas anchas.
        final columns = c.maxWidth < 600
            ? 1
            : c.maxWidth < 1100
            ? 2
            : 3;
        // Filas con el alto de su contenido: la letra grande agranda el texto.
        final rows = (list.length / columns).ceil();
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: rows,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, r) => IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var k = 0; k < columns; k++) ...[
                  if (k > 0) const SizedBox(width: 12),
                  Expanded(
                    child: r * columns + k < list.length
                        ? _PromotionTile(list[r * columns + k], vm: _vm)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PromotionTile extends StatelessWidget {
  const _PromotionTile(this.promo, {required this.vm});

  final Promotion promo;
  final AdminPromotionsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final active = promo.isActive(vm.now);
    return Material(
      color: palette.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle),
      ),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PromotionDetailScreen(promo, vm: vm),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Más chica en teléfonos angostos: deja lugar al text.
              _Thumbnail(
                promo: promo,
                side: MediaQuery.sizeOf(context).width < 360 ? 64 : 88,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      promo.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      promo.body,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.textSecondary),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      clipBehavior: Clip.hardEdge,
                      children: [
                        _Tag(
                          icon: audienceIcon(promo.audience),
                          text: promo.isTest
                              ? 'Solo prueba'
                              : audienceText(promo.audience),
                        ),
                        _Tag(
                          icon: active
                              ? Icons.check_circle_rounded
                              : Icons.timer_off_outlined,
                          text: active ? 'Vigente' : 'Vencida',
                          color: active ? AppColores.success : AppColores.error,
                        ),
                      ],
                    ),
                  ],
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

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.promo, required this.side});

  final Promotion promo;
  final double side;

  @override
  Widget build(BuildContext context) {
    final noImage = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColores.primary, AppColores.brand500],
        ),
      ),
      child: Icon(
        Icons.campaign_rounded,
        color: AppColores.ink900,
        size: side * 0.45,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: side,
        child: promo.imageUrl.isEmpty
            ? noImage
            : CachedNetworkImage(
                imageUrl: promo.imageUrl,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => noImage,
              ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: c),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Detalle de una promoción enviada: imagen, texto completo, público,
/// fechas, estado y cómo la ven los usuarios.
class PromotionDetailScreen extends StatefulWidget {
  const PromotionDetailScreen(this.promotion, {super.key, required this.vm});

  final Promotion promotion;
  final AdminPromotionsViewModel vm;

  @override
  State<PromotionDetailScreen> createState() => _PromotionDetailScreenState();
}

class _PromotionDetailScreenState extends State<PromotionDetailScreen> {
  /// La de la lista en vivo: tras editarla ya trae los cambios.
  Promotion get promo =>
      widget.vm.promotions
          ?.where((p) => p.id == widget.promotion.id)
          .firstOrNull ??
      widget.promotion;

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PromotionEditorScreen(editing: promo)),
    );
    if (saved != true || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Promoción actualizada.')));
  }

  Future<void> _delete() async {
    final ok = await mostrarConfirmacion(
      context,
      titulo: 'Eliminar promoción',
      mensaje:
          'Deja de aparecer en la app y en la lista. La notificación que ya '
          'llegó no se puede retirar.',
      accion: 'Eliminar',
      peligro: true,
    );
    if (!ok || !mounted) return;
    await widget.vm.delete.execute(promo);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    switch (widget.vm.delete.result) {
      case Ok():
        Navigator.of(context).pop();
        messenger.showSnackBar(
          const SnackBar(content: Text('Promoción eliminada.')),
        );
      case Error(:final error):
        messenger.showSnackBar(SnackBar(content: Text('$error')));
      case null:
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.vm,
    builder: (context, _) => _body(),
  );

  Widget _body() {
    final palette = context.palette;
    final active = promo.isActive(widget.vm.now);
    // Cuadrada: es como se recorta (en la ventana se ve en un círculo).
    final image = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(
            aspectRatio: 1,
            child: promo.imageUrl.isEmpty
                ? const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColores.primary, AppColores.brand500],
                      ),
                    ),
                    child: Icon(
                      Icons.campaign_rounded,
                      size: 64,
                      color: AppColores.ink900,
                    ),
                  )
                : CachedNetworkImage(
                    imageUrl: promo.imageUrl,
                    fit: BoxFit.cover,
                  ),
          ),
        ),
      ),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          promo.title,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: palette.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          promo.body,
          style: TextStyle(
            fontSize: 15.5,
            height: 1.45,
            color: palette.textSecondary,
          ),
        ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.borderSubtle),
          ),
          child: Column(
            children: [
              _InfoRow(
                icon: audienceIcon(promo.audience),
                title: 'Público',
                value: promo.isTest
                    ? 'Solo prueba'
                    : audienceText(promo.audience),
              ),
              Divider(height: 1, color: palette.divider),
              _InfoRow(
                icon: Icons.send_rounded,
                title: 'Enviada',
                value: _date(promo.sentAt),
              ),
              Divider(height: 1, color: palette.divider),
              _InfoRow(
                icon: Icons.event_rounded,
                title: 'Se muestra hasta',
                value: _date(promo.expiresAt),
              ),
              Divider(height: 1, color: palette.divider),
              _InfoRow(
                icon: active
                    ? Icons.check_circle_rounded
                    : Icons.timer_off_outlined,
                title: 'Estado',
                value: active ? 'Vigente' : 'Vencida',
                color: active ? AppColores.success : AppColores.error,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          label: 'Ver como la ven los usuarios',
          leading: Icons.visibility_rounded,
          secondary: true,
          onPressed: () => showPromotionPopup(context, promo),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(
        context,
        titulo: 'Detalle de la promoción',
        actions: [
          IconButton(
            tooltip: 'Editar',
            onPressed: _edit,
            icon: const Icon(Icons.edit_rounded),
          ),
          IconButton(
            tooltip: 'Eliminar',
            onPressed: _delete,
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColores.error,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 840;
            return SingleChildScrollView(
              padding: EdgeInsets.all(wide ? 24 : 16),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 1100 : 640),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: image),
                            const SizedBox(width: 32),
                            Expanded(child: info),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [image, const SizedBox(height: 18), info],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.value,
    this.color,
  });

  final IconData icon;
  final String title;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color ?? AppColores.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title, style: TextStyle(color: palette.textSecondary)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: color ?? palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
