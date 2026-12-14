import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'shake.dart';

class ProfileTextField extends StatelessWidget {
  const ProfileTextField({
    super.key,
    required this.label,
    required this.description,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.icon,
    required this.hint,
    required this.error,
    required this.valid,
    required this.trigger,
    this.prefix,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final String description;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final IconData icon;
  final String hint;
  final String? error;
  final bool valid;
  final int trigger;
  final String? prefix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: focusNode,
      builder: (context, _) {
        final palette = context.palette;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final focused = focusNode.hasFocus;
        final hasError = error != null;
        // En oscuro el borde del campo en reposo (`grey300`) casi desaparece
        // contra `surface`; el foco necesita borde + halo para distinguirse.
        final accentColor = hasError ? AppColores.error : AppColores.primary;
        final borderColor = hasError
            ? AppColores.error
            : focused
            ? AppColores.primary
            : palette.grey300;

        return Shake(
          active: hasError,
          trigger: trigger,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: hasError
                      ? AppColores.error
                      : focused
                      ? (isDark ? AppColores.primary : palette.textPrimary)
                      : palette.textPrimary,
                ),
                child: Text(label),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: focused
                      ? (isDark
                            ? Color.alphaBlend(
                                AppColores.primary.withValues(alpha: 0.06),
                                palette.surface,
                              )
                            : palette.surface)
                      : palette.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: borderColor,
                    width: focused || hasError ? 1.8 : 1.2,
                  ),
                  boxShadow: [
                    if (focused)
                      BoxShadow(
                        color: accentColor.withValues(
                          alpha: isDark ? 0.28 : 0.18,
                        ),
                        blurRadius: 14,
                        spreadRadius: 1,
                      ),
                  ],
                ),
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  keyboardType: keyboardType,
                  textInputAction: textInputAction,
                  textCapitalization: textCapitalization,
                  inputFormatters: inputFormatters,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  cursorColor: AppColores.primary,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: TextStyle(
                      color: palette.textSecondary.withValues(alpha: 0.7),
                      fontWeight: FontWeight.w400,
                    ),
                    prefixIcon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: Icon(
                        icon,
                        key: ValueKey(focused || hasError),
                        size: 21,
                        color: hasError
                            ? AppColores.error
                            : focused
                            ? AppColores.primary
                            : palette.textSecondary,
                      ),
                    ),
                    prefixText: prefix == null ? null : '$prefix  ',
                    prefixStyle: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textSecondary,
                    ),
                    suffixIcon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) =>
                          ScaleTransition(scale: anim, child: child),
                      child: valid && !hasError
                          ? const Icon(
                              Icons.check_circle_rounded,
                              key: ValueKey('ok'),
                              color: AppColores.success,
                              size: 21,
                            )
                          : const SizedBox.shrink(key: ValueKey('nada')),
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: error == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: 6, left: 4),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              size: 15,
                              color: AppColores.error,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                error!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColores.error,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
