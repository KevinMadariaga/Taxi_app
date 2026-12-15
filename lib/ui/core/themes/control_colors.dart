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
controlColors(BuildContext context) => _isDark(context) ? _dark : _light;

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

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
