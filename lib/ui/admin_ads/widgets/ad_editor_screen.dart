import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/admin_message/widgets/testers_field.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/map_picker/view_models/map_picker_view_model.dart';
import 'package:taxi_app/ui/map_picker/widgets/map_picker_screen.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/ad_card.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/audience_picker.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/ad_editor_view_model.dart';

/// Crear o editar un anuncio del carrusel. La imagen se recorta en la
/// proporción de la tarjeta y se ve en una vista previa idéntica a la del
/// inicio antes de subirla. El texto y los enlaces (WhatsApp, Instagram)
/// salen al tocar el anuncio.
class AdEditorScreen extends StatefulWidget {
  const AdEditorScreen({
    super.key,
    this.editing,
    this.embedded = false,
    this.onSaved,
    this.viewModel,
  });

  /// `null` = uno nuevo.
  final Ad? editing;

  /// Dentro de otra pantalla con su propia barra (la pestaña "Crear"): sin
  /// Scaffold propio y, al publicar, se limpia en vez de cerrarse.
  final bool embedded;

  /// Después de guardar con éxito.
  final VoidCallback? onSaved;

  /// Para tests.
  final AdEditorViewModel? viewModel;

  @override
  State<AdEditorScreen> createState() => _AdEditorScreenState();
}

class _AdEditorScreenState extends State<AdEditorScreen> {
  late final _vm =
      widget.viewModel ??
      AdEditorViewModel(ads: context.read(), editing: widget.editing);
  final _title = TextEditingController();
  final _detail = TextEditingController();
  final _whatsapp = TextEditingController();
  final _instagram = TextEditingController();

  List<TextEditingController> get _fields => [
    _title,
    _detail,
    _whatsapp,
    _instagram,
  ];

  @override
  void initState() {
    super.initState();
    if (widget.editing case final ad?) {
      _title.text = ad.title;
      _detail.text = ad.detail;
      _whatsapp.text = ad.whatsapp;
      _instagram.text = ad.instagram;
    }
  }

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    if (widget.viewModel == null) _vm.dispose();
    super.dispose();
  }

  bool get _hasDetail => _fields.any((c) => c.text.trim().isNotEmpty);

  Future<void> _pick({bool again = false}) async {
    final ok = again ? await _vm.recrop() : await _vm.pickImage();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el recorte.')),
      );
    }
  }

  bool _pickingPlace = false;

  Future<void> _pickPlace() async {
    // Mientras llega el GPS, un segundo toque abriría otro mapa.
    if (_pickingPlace) return;
    _pickingPlace = true;
    try {
      await _choosePlace();
    } finally {
      _pickingPlace = false;
    }
  }

  Future<void> _choosePlace() async {
    FocusScope.of(context).unfocus();
    final location = context.read<LocationRepository>();
    final start =
        _vm.place?.position ??
        await location.currentPosition() ??
        // Sin GPS: el centro de Bogotá, y se mueve el mapa.
        const Coordinates(4.6486, -74.0628);
    if (!mounted) return;
    final pick = await Navigator.of(context).push<MapPick>(
      MaterialPageRoute(
        builder: (_) => MapPickerScreen(
          initial: start,
          title: 'Ubicación del negocio',
          initialAddress: _vm.place?.address,
        ),
      ),
    );
    if (pick == null) return;
    final address = pick.address.isNotEmpty
        ? pick.address
        : await location.addressFor(pick.position);
    if (mounted) _vm.setPlace((position: pick.position, address: address));
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    await _vm.save.execute((
      title: _title.text,
      detail: _detail.text,
      whatsapp: _whatsapp.text,
      instagram: _instagram.text,
      place: _vm.place,
    ));
    if (!mounted || !_vm.save.completed) return;
    if (widget.embedded) {
      for (final c in _fields) {
        c.clear();
      }
      _vm.clear();
      widget.onSaved?.call();
    } else {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _body(context),
    );
    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: appBarNeutra(
        context,
        titulo: _vm.isEditing ? 'Editar anuncio' : 'Nuevo anuncio',
      ),
      body: body,
    );
  }

  Widget _body(BuildContext context) {
    final palette = context.palette;
    final saving = _vm.save.running;
    final cropped = _vm.croppedImage;
    final Widget? image = cropped != null
        ? Image.memory(cropped, fit: BoxFit.cover)
        : _vm.currentImageUrl.isNotEmpty
        ? CachedNetworkImage(imageUrl: _vm.currentImageUrl, fit: BoxFit.cover)
        : null;
    final label = TextStyle(
      fontWeight: FontWeight.w800,
      color: palette.textPrimary,
    );
    final hint = TextStyle(fontSize: 12.5, color: palette.textSecondary);

    final preview = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Así se verá en el inicio', style: label),
        const SizedBox(height: 8),
        AspectRatio(
          aspectRatio: adAspectRatio,
          child: image == null
              ? _NoImage(onTap: saving ? null : _pick)
              : AdCard(image: image, withDetail: _hasDetail),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppButton(
              label: image == null ? 'Elegir imagen' : 'Cambiar imagen',
              leading: Icons.photo_library_rounded,
              secondary: true,
              expand: false,
              height: 44,
              onPressed: saving ? null : _pick,
            ),
            if (_vm.canRecrop)
              AppButton(
                label: 'Ajustar recorte',
                leading: Icons.crop_rounded,
                secondary: true,
                expand: false,
                height: 44,
                onPressed: saving ? null : () => _pick(again: true),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Al elegirla puedes moverla, acercarla y girarla para que se vea '
          'bien en la tarjeta.',
          style: hint,
        ),
      ],
    );

    void changed(String _) => setState(() {});
    final form = <Widget>[
      Text('Detalle (opcional)', style: label),
      const SizedBox(height: 4),
      Text(
        'Si lo llenas, el anuncio muestra "Ver detalle" y al tocarlo se '
        'abre con este texto y los botones de contacto.',
        style: hint,
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _title,
        maxLength: 60,
        maxLines: null,
        enabled: !saving,
        textInputAction: TextInputAction.next,
        onChanged: changed,
        decoration: const InputDecoration(labelText: 'Nombre del negocio'),
      ),
      TextField(
        controller: _detail,
        maxLength: 300,
        // Crece con el texto: la pantalla se desplaza, no el campo.
        minLines: 2,
        maxLines: null,
        textInputAction: TextInputAction.done,
        enabled: !saving,
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        onChanged: changed,
        decoration: const InputDecoration(labelText: 'Descripción'),
      ),
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: TextField(
            controller: _whatsapp,
            enabled: !saving,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]')),
            ],
            textInputAction: TextInputAction.next,
            onChanged: changed,
            decoration: InputDecoration(
              labelText: 'WhatsApp',
              prefixIcon: const Icon(Icons.chat_rounded),
              errorText: AdEditorViewModel.whatsAppError(_whatsapp.text),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _instagram,
        enabled: !saving,
        textInputAction: TextInputAction.done,
        onChanged: changed,
        decoration: InputDecoration(
          labelText: 'Instagram (@usuario)',
          prefixIcon: const Icon(Icons.camera_alt_rounded),
          errorText: AdEditorViewModel.instagramError(_instagram.text),
        ),
      ),
      const SizedBox(height: 18),
      Text('¿Cuánto tiempo se muestra?', style: label),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final d in [
            if (_vm.isEditing) null,
            AdEditorViewModel.noExpiry,
            ...AdEditorViewModel.dayOptions,
          ])
            ChipSeleccion(
              texto: switch (d) {
                null => 'Mantener',
                AdEditorViewModel.noExpiry => 'Sin vencimiento',
                _ => daysText(d),
              },
              seleccionado: _vm.days == d,
              onSeleccionar: saving ? null : () => _vm.setDays(d),
            ),
        ],
      ),
      const SizedBox(height: 18),
      Text('Ubicación del negocio (opcional)', style: label),
      const SizedBox(height: 8),
      if (_vm.place case final place?) ...[
        Text(
          place.address.isEmpty ? 'Punto marcado en el mapa' : place.address,
          style: hint,
        ),
        const SizedBox(height: 8),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          AppButton(
            label: _vm.place == null ? 'Marcar en el mapa' : 'Cambiar',
            leading: Icons.place_rounded,
            secondary: true,
            expand: false,
            height: 44,
            onPressed: saving ? null : _pickPlace,
          ),
          if (_vm.place != null)
            AppButton(
              label: 'Quitar',
              leading: Icons.close_rounded,
              secondary: true,
              expand: false,
              height: 44,
              onPressed: saving ? null : () => _vm.setPlace(null),
            ),
        ],
      ),
      const SizedBox(height: 18),
      Text('¿A quién le sale?', style: label),
      const SizedBox(height: 8),
      AudiencePicker(
        value: _vm.audience,
        onChanged: saving ? null : _vm.setAudience,
      ),
      const SizedBox(height: 8),
      TestersField(
        testers: _vm.testers,
        audience: _vm.audience,
        onChanged: saving ? null : _vm.setTesters,
      ),
      if (_vm.error case final error?)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(error, style: const TextStyle(color: AppColores.error)),
        ),
      const SizedBox(height: 20),
      AppButton(
        label: saving
            ? 'Guardando...'
            : _vm.testers != null
            ? 'Guardar prueba'
            : (_vm.editing?.isTest ?? false)
            ? 'Publicar para todos'
            : (_vm.isEditing ? 'Guardar cambios' : 'Publicar anuncio'),
        leading: _vm.isEditing ? Icons.save_rounded : Icons.publish_rounded,
        loading: saving,
        onPressed: saving ? null : _save,
      ),
    ];

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 840;
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.all(wide ? 24 : 16),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 1100 : 640),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: preview),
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
                          preview,
                          const SizedBox(height: 22),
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

class _NoImage extends StatelessWidget {
  const _NoImage({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle, width: 1.5),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.add_photo_alternate_rounded,
              size: 40,
              color: AppColores.primary,
            ),
            const SizedBox(height: 8),
            Text(
              'Toca para elegir la imagen',
              style: TextStyle(color: palette.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
