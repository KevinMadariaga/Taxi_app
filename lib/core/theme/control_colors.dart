import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Colores del estándar "Negro y ámbar" (`AGENTS.md`) que comparten botones,
/// cuadros de texto y opciones para elegir.
///
/// [border] es el contorno en reposo, [focus] el del cuadro donde se escribe y
/// el de la opción elegida, y [primaryBorder] el del botón principal: en oscuro
/// su relleno casi no se distingue del fondo y lo marca el ámbar.
({
  Color primary,
  Color primaryBorder,
  Color border,
  Color focus,
  Color error,
  Color disabled,
  Color onDisabled,
})
controlColors(BuildContext context) =>
    controlColorsFor(Theme.of(context).brightness);

/// Para armar el tema, donde aún no hay `context`.
({
  Color primary,
  Color primaryBorder,
  Color border,
  Color focus,
  Color error,
  Color disabled,
  Color onDisabled,
})
controlColorsFor(Brightness brightness) =>
    brightness == Brightness.dark ? _dark : _light;

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// Lo que no se puede deshacer, y emergencias. Va sobre `ElevatedButton` o
/// `FilledButton`: alto, forma y bloqueado los pone el tema.
final dangerButtonStyle = _solid(AppColores.error);

/// Peligro que abre una confirmación o va junto al botón principal.
ButtonStyle dangerOutlinedStyle(BuildContext context) {
  final color = _isDark(context) ? _dark.error : AppColores.danger;
  return OutlinedButton.styleFrom(
    foregroundColor: color,
    iconColor: color,
    backgroundColor: context.palette.surface,
    side: BorderSide(color: color, width: 1.5),
  );
}

final whatsAppButtonStyle = _solid(const Color(0xFF15803D));

// Sin borde: en oscuro el tema le pone el ámbar del botón principal.
ButtonStyle _solid(Color color) => ButtonStyle(
  backgroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.disabled) ? null : color,
  ),
  foregroundColor: _unlessDisabled(Colors.white),
  iconColor: _unlessDisabled(Colors.white),
  side: const WidgetStatePropertyAll(BorderSide.none),
);

WidgetStateProperty<Color?> _unlessDisabled(Color color) =>
    WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled) ? null : color,
    );

const _light = (
  primary: AppColores.ink900,
  primaryBorder: AppColores.ink900,
  border: Color(0xFF878E98),
  focus: AppColores.ink900,
  error: Color(0xFFC62828),
  disabled: AppColores.ink200,
  onDisabled: Color(0xFF5C6570),
);

final _dark = (
  primary: AppColores.ink700,
  primaryBorder: AppColores.primary,
  border: AppPalette.dark.grey600,
  focus: AppColores.primary,
  error: const Color(0xFFFF8A84),
  disabled: AppPalette.dark.ink200,
  onDisabled: AppPalette.dark.ink500,
);
