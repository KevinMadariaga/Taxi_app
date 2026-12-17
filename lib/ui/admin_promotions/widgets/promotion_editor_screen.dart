import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/promotion_editor_view_model.dart';

/// El admin arma una promoción (imagen opcional, título, mensaje, público y
/// vigencia). Llega por notificación y sale como ventana en el inicio de
/// cada usuario del público elegido, una sola vez, mientras esté vigente.
class PromotionEditorScreen extends StatefulWidget {
  const PromotionEditorScreen({
    super.key,
    this.editing,
    this.embedded = false,
    this.onSent,
  });

  /// Con valor: la corrige en vez de crear una (no reenvía la notificación).
  final Promotion? editing;

  /// Dentro de otra pantalla con su propia barra (la pestaña "Crear"): sin
  /// Scaffold propio.
  final bool embedded;

  /// Después de enviar con éxito.
  final VoidCallback? onSent;

  @override
  State<PromotionEditorScreen> createState() => _PromotionEditorScreenState();
}

class _PromotionEditorScreenState extends State<PromotionEditorScreen> {
  late final _vm = PromotionEditorViewModel(
    promotions: context.read(),
    editing: widget.editing,
  );
  final _title = TextEditingController();
  final _body = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.editing case final p?) {
      _title.text = p.title;
      _body.text = p.body;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _vm.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (!await _vm.pickImage() && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el recorte.')),
      );
    }
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    await _vm.save.execute((title: _title.text, body: _body.text));
    if (!mounted || !_vm.save.completed) return;
    if (_vm.isEditing) {
      Navigator.of(context).pop(true);
      return;
    }
    // Es una sección del panel, no una ruta que se cierra: queda lista para
    // la siguiente.
    _title.clear();
    _body.clear();
    _vm.clear();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Promoción enviada.')));
    widget.onSent?.call();
  }

  @override
  Widget build(BuildContext context) {
    final body = ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _content(context),
    );
    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: appBarNeutra(
        context,
        titulo: _vm.isEditing ? 'Editar promoción' : 'Enviar promoción',
      ),
      body: body,
    );
  }

  Widget _content(BuildContext context) {
    final palette = context.palette;
    final busy = _vm.save.running;
    final editing = _vm.isEditing;
    final intro = Text(
      editing
          ? 'Los cambios se ven la próxima vez que abran la promoción. No se '
                'vuelve a enviar la notificación.'
          : 'Les llega como notificación y les sale como ventana en el inicio '
                'de la app, una sola vez.',
      style: TextStyle(color: palette.textSecondary, height: 1.35),
    );
    final image = _ImagePicker(
      image: _vm.image,
      imageUrl: _vm.currentImageUrl,
      onPick: busy ? null : _pick,
      onRemove: busy ? null : _vm.removeImage,
    );
    final form = <Widget>[
      TextField(
        controller: _title,
        maxLength: 80,
        maxLines: null,
        enabled: !busy,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'Título'),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _body,
        maxLength: 300,
        // Crece con el texto: la pantalla se desplaza, no el campo.
        minLines: 2,
        maxLines: null,
        enabled: !busy,
        textInputAction: TextInputAction.done,
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        decoration: const InputDecoration(labelText: 'Mensaje'),
      ),
      const SizedBox(height: 12),
      const _Label('¿A quién le sale?'),
      const SizedBox(height: 8),
      _AudiencePicker(
        value: _vm.audience,
        onChanged: busy ? null : _vm.setAudience,
      ),
      const SizedBox(height: 16),
      const _Label('¿Hasta cuándo se muestra la ventana?'),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (editing)
            ChipSeleccion(
              texto: 'Mantener',
              seleccionado: _vm.days == null,
              onSeleccionar: busy ? null : () => _vm.setDays(null),
            ),
          for (final d in PromotionEditorViewModel.dayOptions)
            ChipSeleccion(
              texto: daysText(d),
              seleccionado: _vm.days == d,
              onSeleccionar: busy ? null : () => _vm.setDays(d),
            ),
        ],
      ),
      if (_vm.error case final error?)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(error, style: const TextStyle(color: AppColores.error)),
        ),
      const SizedBox(height: 20),
      AppButton(
        label: busy
            ? (editing ? 'Guardando...' : 'Enviando...')
            : (editing ? 'Guardar cambios' : 'Enviar promoción'),
        leading: editing ? Icons.save_rounded : Icons.send_rounded,
        loading: busy,
        onPressed: busy ? null : _send,
      ),
    ];

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 840;
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: wide
                ? const EdgeInsets.all(24)
                : const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 1100 : 640),
                child: wide
                    // Ancho: imagen a la izquierda y formulario a la derecha.
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                intro,
                                const SizedBox(height: 16),
                                image,
                              ],
                            ),
                          ),
                          const SizedBox(width: 32),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: form,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          intro,
                          const SizedBox(height: 16),
                          image,
                          const SizedBox(height: 16),
                          ...form,
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontWeight: FontWeight.w700,
      color: context.palette.textPrimary,
    ),
  );
}

/// Vista previa circular, como sale en la ventana de la promoción.
class _ImagePicker extends StatelessWidget {
  const _ImagePicker({
    required this.image,
    required this.imageUrl,
    required this.onPick,
    required this.onRemove,
  });

  final Uint8List? image;

  /// La ya subida (al editar), si no se eligió otra.
  final String imageUrl;
  final VoidCallback? onPick;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasImage = image != null || imageUrl.isNotEmpty;
    return Column(
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Material(
                      shape: CircleBorder(
                        side: BorderSide(
                          color: hasImage
                              ? AppColores.primary
                              : palette.borderSubtle,
                          width: hasImage ? 4 : 1.5,
                        ),
                      ),
                      color: palette.surface,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onPick,
                        child: !hasImage
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.add_photo_alternate_rounded,
                                    size: 40,
                                    color: AppColores.primary,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Agregar image\n(opcional)',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              )
                            : image != null
                            ? Image.memory(image!, fit: BoxFit.cover)
                            : CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                              ),
                      ),
                    ),
                  ),
                  if (hasImage)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: IconButton.filled(
                        tooltip: 'Quitar image',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                        ),
                        onPressed: onRemove,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (hasImage)
          TextButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.crop_rounded),
            label: const Text('Cambiar o recortar'),
          ),
      ],
    );
  }
}

/// Público de la promoción. Tres cards con el ícono arriba y el text
/// abajo (el text se achica antes que cortarse); en un ancho muy angosto
/// se apilan como filas para que "Conductores" siempre se lea completo.
class _AudiencePicker extends StatelessWidget {
  const _AudiencePicker({required this.value, required this.onChanged});

  final PromotionAudience value;
  final ValueChanged<PromotionAudience>? onChanged;

  static const _options = [
    (PromotionAudience.clients, Icons.person_rounded, 'Clientes'),
    (PromotionAudience.drivers, Icons.local_taxi_rounded, 'Conductores'),
    (PromotionAudience.everyone, Icons.groups_rounded, 'Todos'),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final stacked = c.maxWidth < 300;
        final cards = [
          for (final (a, icon, text) in _options)
            _AudienceOption(
              icon: icon,
              text: text,
              selected: value == a,
              stackedRow: stacked,
              onTap: onChanged == null ? null : () => onChanged!(a),
            ),
        ];
        if (stacked) {
          return Column(
            children: [
              for (final t in cards)
                Padding(padding: const EdgeInsets.only(bottom: 8), child: t),
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: cards[i]),
            ],
          ],
        );
      },
    );
  }
}

class _AudienceOption extends StatelessWidget {
  const _AudienceOption({
    required this.icon,
    required this.text,
    required this.selected,
    required this.stackedRow,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final bool selected;
  final bool stackedRow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final controls = controlColors(context);
    final color = selected ? controls.primaryBorder : controls.border;
    final label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          color: selected ? Colors.white : palette.textPrimary,
        ),
      ),
    );
    final iconWidget = Icon(
      icon,
      color: selected ? AppColores.primary : palette.textSecondary,
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        // Elegida: con los colores del botón principal.
        color: selected ? controls.primary : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: color, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            // Área táctil mínima de 48 px.
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: stackedRow
                  ? Row(
                      children: [
                        iconWidget,
                        const SizedBox(width: 10),
                        Flexible(child: label),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [iconWidget, const SizedBox(height: 4), label],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
