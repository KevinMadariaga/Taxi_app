import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/vehicle_card_view_model.dart';

/// Fotos de la tarjeta de propiedad (004 RF-39). La cámara del sistema no
/// deja dibujar encima: el marco guía va antes de cada foto y la vista previa
/// la muestra en el formato de la tarjeta (plan D-33).
///
/// Sin [submits] se cierra con las [CardPhotos]; con [submits] las envía
/// como tarjeta suelta y se cierra con `true`.
class VehicleCardScreen extends StatefulWidget {
  const VehicleCardScreen({
    super.key,
    required this.type,
    this.submits = false,
    this.takePhoto,
  });

  /// `carro` o `moto`.
  final String type;
  final bool submits;

  /// Solo para pruebas: en la app, la cámara trasera.
  final TakeCardPhoto? takePhoto;

  @override
  State<VehicleCardScreen> createState() => _VehicleCardScreenState();
}

class _VehicleCardScreenState extends State<VehicleCardScreen> {
  late final _vm = VehicleCardViewModel(
    type: widget.type,
    submits: widget.submits,
    auth: context.read(),
    users: context.read(),
    takePhoto: widget.takePhoto,
  );

  // Tarjeta de propiedad de Colombia: 85,6 × 54 mm.
  static const _cardRatio = 85.6 / 54;

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    await _vm.capture.execute();
    if (!mounted) return;
    if (_vm.capture.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se pudo usar la cámara',
        mensaje: error is AppException
            ? error.message
            : 'No se pudo abrir la cámara. Intenta de nuevo.',
      );
    }
  }

  Future<void> _use() async {
    _vm.usePhoto();
    final photos = _vm.photos;
    if (photos == null) return;
    if (!widget.submits) {
      Navigator.of(context).pop(photos);
      return;
    }
    await _vm.submit.execute();
    if (!mounted) return;
    switch (_vm.submit.result) {
      case Ok():
        Navigator.of(context).pop(true);
      case Error(:final error):
        mostrarAvisoAdvertencia(
          context,
          titulo: 'No se pudo enviar la tarjeta',
          mensaje: error is AppException
              ? error.message
              : 'Revisa tu conexión e inténtalo de nuevo.',
        );
      case null:
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _vm, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final palette = context.palette;
    final front = _vm.side == CardSide.front;
    final preview = _vm.preview;
    final busy = _vm.capture.running || _vm.submit.running;
    final vehicle = widget.type == 'moto' ? 'moto' : 'carro';
    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: 'Tarjeta de propiedad'),
      bottomNavigationBar: _BottomBar(
        children: preview == null
            ? [
                Expanded(
                  child: AppButton(
                    label: 'Abrir cámara',
                    leading: Icons.photo_camera_rounded,
                    loading: _vm.capture.running,
                    onPressed: _capture,
                  ),
                ),
              ]
            : [
                Expanded(
                  child: AppButton(
                    label: 'Repetir',
                    secondary: true,
                    onPressed: busy ? null : _capture,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton(
                    label: 'Usar foto',
                    loading: _vm.submit.running,
                    onPressed: busy ? null : _use,
                  ),
                ),
              ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  front ? 'Paso 1 de 2' : 'Paso 2 de 2',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  front ? 'Foto del frente' : 'Foto del reverso',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  preview != null
                      ? '¿Se leen bien la placa y todos los datos? Si no, '
                            'repítela.'
                      : 'Toma una foto del frente y otra del reverso de la '
                            'tarjeta de propiedad (licencia de tránsito) de tu '
                            '$vehicle. Un administrador de Ride la revisará con '
                            'tu placa. Solo la ven tú y los administradores.',
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.4,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                AspectRatio(
                  aspectRatio: _cardRatio,
                  child: preview != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.memory(
                            preview,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            semanticLabel: front
                                ? 'Foto del frente de la tarjeta'
                                : 'Foto del reverso de la tarjeta',
                          ),
                        )
                      : _Guide(front: front),
                ),
                if (preview == null) ...[
                  const SizedBox(height: 20),
                  const _Tip(
                    Icons.wb_sunny_outlined,
                    'Ponla sobre una mesa, con buena luz y sin reflejos.',
                  ),
                  const _Tip(
                    Icons.crop_free_rounded,
                    'Acerca el teléfono hasta que la tarjeta llene casi toda '
                    'la foto, con las cuatro esquinas a la vista.',
                  ),
                  const _Tip(
                    Icons.text_fields_rounded,
                    'Que se lean la placa y todos los datos, sin dedos '
                    'encima.',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// El marco con la forma de la tarjeta: así debe verse en la foto.
class _Guide extends StatelessWidget {
  const _Guide({required this.front});

  final bool front;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColores.primary, width: 2),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  front ? Icons.badge_outlined : Icons.flip_rounded,
                  size: 44,
                  color: AppColores.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  front ? 'Frente de la tarjeta' : 'Reverso de la tarjeta',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: palette.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.4,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      decoration: BoxDecoration(
        color: palette.background,
        border: Border(top: BorderSide(color: palette.borderSubtle)),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Row(children: children),
          ),
        ),
      ),
    );
  }
}
