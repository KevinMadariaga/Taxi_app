import 'dart:io';

import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

class AvatarPicker extends StatelessWidget {
  const AvatarPicker({
    super.key,
    required this.selectedFile,
    required this.networkUrl,
    required this.enabled,
    required this.validating,
    required this.hasError,
    required this.size,
    required this.onTap,
  });

  final File? selectedFile;
  final String? networkUrl;
  final bool enabled;
  final bool validating;
  final bool hasError;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    ImageProvider? image;
    if (selectedFile != null) {
      image = FileImage(selectedFile!);
    } else if ((networkUrl ?? '').isNotEmpty) {
      image = NetworkImage(networkUrl!);
    }
    final borderColor = hasError
        ? AppColores.error
        : image != null
        ? AppColores.success
        : AppColores.primary.withValues(alpha: 0.5);

    return Semantics(
      button: true,
      label: image == null
          ? 'Agregar foto de perfil'
          : 'Cambiar foto de perfil',
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: size + 8,
          height: size + 8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: size + 8,
                height: size + 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 2.5),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Container(
                  key: ValueKey(image),
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColores.primary.withValues(alpha: 0.12),
                    image: image != null
                        ? DecorationImage(image: image, fit: BoxFit.cover)
                        : null,
                  ),
                  child: image == null
                      ? Icon(
                          Icons.add_a_photo_outlined,
                          size: size * 0.36,
                          color: AppColores.primary,
                        )
                      : null,
                ),
              ),
              if (validating)
                Container(
                  width: size,
                  height: size,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black45,
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 2,
                bottom: 2,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColores.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: palette.background, width: 3),
                  ),
                  child: Icon(
                    image == null
                        ? Icons.photo_camera_rounded
                        : Icons.edit_rounded,
                    size: 17,
                    color: Colors.black,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
