import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Título de sección + tarjeta con los campos (sin separadores: cada campo ya
/// trae su propio borde).
class ProfileFieldGroup extends StatelessWidget {
  const ProfileFieldGroup(this.title, this.fields, {super.key});

  final String title;
  final List<Widget> fields;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: palette.textSecondary,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.only(top: 4),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: fields,
          ),
        ),
      ],
    );
  }
}

/// Campo con label arriba y borde del tema.
class ProfileField extends StatelessWidget {
  const ProfileField({
    super.key,
    required this.label,
    required this.controller,
    required this.icon,
    required this.hint,
    required this.enabled,
    this.prefix,
    this.maxWidth = double.infinity,
    this.action = TextInputAction.next,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final String hint;
  final bool enabled;
  final String? prefix;

  /// Cuadro corto para datos cortos (celular, placa).
  final double maxWidth;
  final TextInputAction action;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            textInputAction: action,
            textCapitalization: textCapitalization,
            inputFormatters: inputFormatters,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontWeight: FontWeight.w400,
                color: palette.textSecondary.withValues(alpha: 0.7),
              ),
              constraints: BoxConstraints(maxWidth: maxWidth),
              prefixIcon: Icon(icon, size: 21, color: palette.textSecondary),
              prefixText: prefix == null ? null : '$prefix  ',
              prefixStyle: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: palette.textSecondary,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
