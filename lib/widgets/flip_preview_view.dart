import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// Muestra la foto recién tomada con opción de voltearla (espejo horizontal),
/// útil cuando la cámara frontal entrega la imagen invertida respecto a lo
/// que el usuario vio en la vista previa. Devuelve el archivo final (volteado
/// o no) o `null` si el usuario cancela.
Future<File?> showFlipPreview(BuildContext context, {required File imageFile}) {
  return Navigator.push<File>(
    context,
    MaterialPageRoute(builder: (_) => FlipPreviewView(imageFile: imageFile)),
  );
}

class FlipPreviewView extends StatefulWidget {
  const FlipPreviewView({super.key, required this.imageFile});

  final File imageFile;

  @override
  State<FlipPreviewView> createState() => _FlipPreviewViewState();
}

class _FlipPreviewViewState extends State<FlipPreviewView> {
  bool _flipped = false;
  bool _saving = false;

  Future<void> _confirm() async {
    if (!_flipped) {
      Navigator.pop(context, widget.imageFile);
      return;
    }

    setState(() => _saving = true);
    try {
      final bytes = await widget.imageFile.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        if (mounted) Navigator.pop(context, widget.imageFile);
        return;
      }

      final flipped = img.flipHorizontal(decoded);
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/flipped_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final file = File(path)
        ..writeAsBytesSync(img.encodeJpg(flipped, quality: 92));

      if (mounted) Navigator.pop(context, file);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Editor de foto en oscuro en ambos temas, igual que la pantalla nativa
    // de recorte que viene después (`ImageCropperService`): la foto resalta
    // y los dos pasos se ven como uno solo.
    return Scaffold(
      backgroundColor: _editorBackground,
      appBar: AppBar(
        backgroundColor: _editorBackground,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: IconButton(
          tooltip: 'Cancelar',
          icon: const Icon(Icons.close_rounded),
          onPressed: _saving ? null : () => Navigator.pop(context),
        ),
        title: const Text(
          'Revisa tu foto',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double size = [
              constraints.maxWidth * 0.72,
              constraints.maxHeight * 0.5,
              320.0,
            ].reduce((a, b) => a < b ? a : b);

            return Center(
              child: ConstrainedBox(
                // Centrado con ancho máximo: en tablet no se estira.
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Column(
                    children: [
                      Expanded(child: Center(child: _preview(size))),
                      const Text(
                        '¿Se ve como en un espejo? Voltéala para que quede '
                        'como te ven los demás.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: AppButton(
                              label: 'Voltear',
                              icon: Icons.flip_rounded,
                              secondary: true,
                              dark: true,
                              onPressed: _saving
                                  ? null
                                  : () => setState(() => _flipped = !_flipped),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: AppButton(
                              label: 'Continuar',
                              icon: Icons.arrow_forward_rounded,
                              dark: true,
                              loading: _saving,
                              onPressed: _confirm,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Vista previa en círculo, como se verá en el perfil. Al voltear, la
  /// foto gira sobre su eje (escala horizontal de 1 a -1).
  Widget _preview(double size) {
    return Container(
      width: size + 10,
      height: size + 10,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColores.primary, width: 3),
      ),
      child: ClipOval(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _flipped ? -1.0 : 1.0),
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 320),
          curve: Curves.easeInOutCubic,
          builder: (context, scaleX, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(scaleX, 1, 1),
            child: child,
          ),
          child: Image.file(
            widget.imageFile,
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}

const Color _editorBackground = Color(0xFF0E0E10);
