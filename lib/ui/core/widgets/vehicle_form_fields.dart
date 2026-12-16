import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/widgets/campos_modelo_color.dart';

import '../vehicle_form.dart';

/// Foto, placa, modelo y color de un vehículo: registro de conductor y Mis
/// vehículos.
class VehicleFormFields extends StatelessWidget {
  const VehicleFormFields({
    super.key,
    required this.type,
    required this.photo,
    required this.photoUrl,
    required this.plate,
    required this.model,
    required this.color,
    required this.errors,
    required this.onPickPhoto,
    required this.onChanged,
    this.enabled = true,
  });

  final VehicleType type;

  /// La nueva, aún sin guardar; si no hay, se muestra la de [photoUrl].
  final File? photo;
  final String photoUrl;
  final TextEditingController plate;
  final TextEditingController model;
  final TextEditingController color;
  final VehicleErrors errors;
  final VoidCallback onPickPhoto;
  final VoidCallback onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    // "del carro" / "de la moto".
    final ofType = type == VehicleType.moto ? 'de la moto' : 'del carro';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormSectionTitle(
          'Foto $ofType',
          'De lado o de frente, con la placa visible y buena luz. El pasajero '
              'la verá para reconocerte.',
        ),
        _photo(context),
        _FieldError(errors.photo),
        const SizedBox(height: 26),
        FormSectionTitle(
          'Placa $ofType',
          'Tal como aparece en el vehículo, sin espacios ni guiones.',
        ),
        _plateField(context),
        _FieldError(errors.plate),
        const SizedBox(height: 26),
        CamposModeloColor(
          modeloController: model,
          colorController: color,
          tipo: type.label.toLowerCase(),
          errorModelo: errors.model,
          errorColor: errors.color,
          enabled: enabled,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _photo(BuildContext context) {
    final palette = context.palette;
    final colors = controlColors(context);
    final file = photo;
    final hasPhoto = file != null || photoUrl.isNotEmpty;

    final Widget content;
    if (file != null) {
      content = Image.file(file, fit: BoxFit.cover, cacheWidth: 900);
    } else if (photoUrl.isNotEmpty) {
      content = CachedNetworkImage(
        imageUrl: photoUrl,
        fit: BoxFit.cover,
        memCacheWidth: 900,
        placeholder: (_, _) => const Center(
          child: CircularProgressIndicator(color: AppColores.primary),
        ),
        errorWidget: (_, _, _) => Center(
          child: Icon(
            Icons.broken_image_outlined,
            size: 40,
            color: palette.textSecondary,
          ),
        ),
      );
    } else {
      content = FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColores.primary.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.add_a_photo_outlined,
                color: AppColores.primary,
                size: 26,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Toca para agregar la foto',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: errors.photo != null ? colors.error : colors.border,
          width: errors.photo != null ? 2 : 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onPickPhoto : null,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [content, if (hasPhoto) const _ChangePill()],
          ),
        ),
      ),
    );
  }

  Widget _plateField(BuildContext context) {
    final palette = context.palette;
    final colors = controlColors(context);
    final hasError = errors.plate != null;
    // Del ancho de una placa, no de la pantalla.
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 200,
        child: TextField(
          textAlign: TextAlign.center,
          controller: plate,
          enabled: enabled,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(7),
            TextInputFormatter.withFunction(
              (_, next) => next.copyWith(text: next.text.toUpperCase()),
            ),
          ],
          onChanged: (_) => onChanged(),
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: 3,
            color: palette.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: 'ABC123',
            hintStyle: TextStyle(
              letterSpacing: 3,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary.withValues(alpha: 0.6),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 16,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: hasError ? colors.error : colors.border,
                width: hasError ? 2 : 1.5,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: hasError ? colors.error : colors.focus,
                width: 2,
              ),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: palette.grey200),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChangePill extends StatelessWidget {
  const _ChangePill();

  @override
  Widget build(BuildContext context) => Positioned(
    right: 10,
    bottom: 10,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(99),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(Icons.edit_rounded, size: 15, color: Colors.white),
          Text(
            'Cambiar',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Título de una parte del formulario con su ayuda debajo.
class FormSectionTitle extends StatelessWidget {
  const FormSectionTitle(this.title, this.help, {super.key});

  final String title;
  final String help;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          Text(
            help,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.message);

  final String? message;

  @override
  Widget build(BuildContext context) {
    final color = controlColors(context).error;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: message == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Row(
                spacing: 6,
                children: [
                  Icon(Icons.info_outline_rounded, size: 15, color: color),
                  Expanded(
                    child: Text(
                      message!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Carro o moto, lado a lado. [status] va debajo del nombre ("En uso").
class VehicleTypeSelector extends StatelessWidget {
  const VehicleTypeSelector({
    super.key,
    required this.selected,
    required this.onSelected,
    this.status,
  });

  final VehicleType selected;

  /// `null` = bloqueado mientras se guarda.
  final ValueChanged<VehicleType>? onSelected;
  final Widget Function(VehicleType type)? status;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      for (final type in VehicleType.values)
        Expanded(child: _card(context, type)),
    ],
  );

  Widget _card(BuildContext context, VehicleType type) {
    final palette = context.palette;
    final colors = controlColors(context);
    final isSelected = type == selected;
    final onSelected = this.onSelected;
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isSelected ? colors.focus : colors.border,
            width: isSelected ? 2 : 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelected == null ? null : () => onSelected(type),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 18, 8, 14),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        type == VehicleType.moto
                            ? Icons.two_wheeler_rounded
                            : Icons.directions_car_filled_rounded,
                        size: 36,
                        color: isSelected
                            ? AppColores.primary
                            : palette.textSecondary,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        type.label,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: isSelected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (status case final status?) ...[
                        const SizedBox(height: 6),
                        status(type),
                      ],
                    ],
                  ),
                ),
              ),
              if (isSelected)
                const Positioned(
                  top: 10,
                  right: 10,
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 20,
                    color: AppColores.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
