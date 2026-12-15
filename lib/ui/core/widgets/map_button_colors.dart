import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Colores de los botones que flotan sobre un mapa. En oscuro van claros: el
/// `surface` oscuro es casi el mismo color del mapa y el botón se perdía.
({Color background, Color foreground}) mapButtonColors(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? (background: context.palette.textPrimary, foreground: AppColores.ink900)
    : (
        background: context.palette.surface,
        foreground: context.palette.textPrimary,
      );
