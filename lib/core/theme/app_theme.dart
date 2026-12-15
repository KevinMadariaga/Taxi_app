import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/app_tamano.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

class AppThemeConfig {
  static ThemeData get lightTheme => _build(AppPalette.light, Brightness.light);

  static ThemeData get darkTheme => _build(AppPalette.dark, Brightness.dark);

  /// Único builder para ambos temas: recibe la paleta (`AppPalette.light` o
  /// `.dark`) y arma un `ThemeData` equivalente en estructura, así que no hay
  /// que mantener dos copias del mismo `ThemeData` sincronizadas a mano. Los
  /// colores de marca (`AppColores.primary`, `error`, etc.) son iguales en
  /// los dos modos y se leen directo de `AppColores`.
  static ThemeData _build(AppPalette p, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = isDark
        ? ColorScheme.dark(
            primary: AppColores.primary,
            secondary: AppColores.secondary,
            error: AppColores.error,
            surface: p.surface,
            onSurface: p.textPrimary,
            onPrimary: AppColores.ink900,
            outline: p.divider,
            surfaceContainerHighest: p.cardBackground,
          )
        : ColorScheme.light(
            primary: AppColores.primary,
            secondary: AppColores.secondary,
            error: AppColores.error,
            surface: p.surface,
            onSurface: p.textPrimary,
            onPrimary: AppColores.ink900,
            outline: p.divider,
            surfaceContainerHighest: p.cardBackground,
          );

    // Estándar "Negro y ámbar" (`AGENTS.md`): un botón sin estilo propio ya
    // sale bien. Solo se personaliza lo que cambia de significado (peligro,
    // WhatsApp).
    final controls = controlColorsFor(brightness);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    OutlineInputBorder inputBorder(Color color, double width) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );
    const buttonText = TextStyle(fontSize: 16, fontWeight: FontWeight.w800);
    final primaryButton =
        ElevatedButton.styleFrom(
          backgroundColor: controls.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: controls.disabled,
          disabledForegroundColor: controls.onDisabled,
          iconColor: AppColores.primary,
          disabledIconColor: controls.onDisabled,
          elevation: 0,
          shape: buttonShape,
          textStyle: buttonText,
        ).copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => !isDark || states.contains(WidgetState.disabled)
                ? BorderSide.none
                : BorderSide(color: controls.primaryBorder, width: 2),
          ),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: p.background,
      extensions: [p],

      colorScheme: colorScheme,

      // Todos los AppBar de la app usan el color de marca fijo (amarillo)
      // con texto/íconos blancos: mismo aspecto en claro y oscuro, así que
      // nunca hay que resolver contraste contra una superficie que cambia
      // de color entre temas.
      appBarTheme: AppBarTheme(
        backgroundColor: AppColores.primary,
        // Contenido oscuro sobre el ámbar: blanco quedaba en 1.8:1.
        foregroundColor: AppColores.ink900,
        elevation: 0,
        centerTitle: true,
        // Sin `iconTheme` a propósito: si se fija acá, le gana al
        // `foregroundColor` de cada AppBar y la flecha "atrás" de las AppBar
        // neutras (`appBarNeutra`, fondo `palette.background`) salía blanca
        // sobre blanco en modo claro. Sin él, los íconos toman el
        // `foregroundColor` de la AppBar: oscuro en las de marca (el de
        // arriba), `palette.textPrimary` en las neutras.
        titleTextStyle: TextStyle(
          fontSize: AppTamano.title,
          fontWeight: FontWeight.bold,
          color: AppColores.ink900,
        ),
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: AppColores.primary,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
      ),

      textTheme: TextTheme(
        titleLarge: TextStyle(
          fontSize: AppTamano.title,
          fontWeight: FontWeight.bold,
          color: p.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: AppTamano.subtitle,
          fontWeight: FontWeight.w600,
          color: p.textPrimary,
        ),
        bodyMedium: TextStyle(fontSize: AppTamano.body, color: p.textSecondary),
        // Lo usan de base chips y botones de texto: blanco fijo dejaba las
        // etiquetas de los chips blancas sobre fondo claro en modo claro.
        // Los botones igual pintan con su `foregroundColor`.
        labelLarge: TextStyle(
          fontSize: AppTamano.subtitle,
          color: p.textPrimary,
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: primaryButton.copyWith(
          minimumSize: WidgetStatePropertyAll(
            Size(double.infinity, AppTamano.buttonHeight),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: primaryButton.copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        ),
      ),

      // Botones de texto: el naranja principal como texto sobre
      // fondo claro no se lee; en claro va el naranja oscuro (5.3:1), en
      // oscuro el principal (9:1).
      // El ícono del botón sí va en el naranja principal en ambos modos (el
      // texto necesita el oscuro para leerse; el ícono es decorativo).
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark ? AppColores.primary : AppColores.primaryDark,
          iconColor: AppColores.primary,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          // En oscuro, `surface` es el fondo de las hojas: no se distinguía.
          backgroundColor: isDark ? p.grey200 : p.surface,
          disabledForegroundColor: controls.onDisabled,
          side: BorderSide(color: controls.border, width: 1.5),
          minimumSize: const Size(64, 48),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? p.background : p.surface,
        hintStyle: TextStyle(color: p.textSecondary),
        labelStyle: TextStyle(color: p.textSecondary),
        floatingLabelStyle: TextStyle(
          color: p.textPrimary,
          fontWeight: FontWeight.w700,
        ),
        prefixIconColor: p.textSecondary,
        errorStyle: TextStyle(
          color: controls.error,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        errorMaxLines: 2,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: inputBorder(controls.border, 1.5),
        enabledBorder: inputBorder(controls.border, 1.5),
        disabledBorder: inputBorder(p.grey300, 1.5),
        focusedBorder: inputBorder(controls.focus, 2),
        errorBorder: inputBorder(controls.error, 2),
        focusedErrorBorder: inputBorder(controls.error, 2),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: controls.focus,
        selectionColor: AppColores.primary.withValues(alpha: 0.35),
        selectionHandleColor: controls.focus,
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: TextStyle(
          fontSize: AppTamano.subtitle,
          fontWeight: FontWeight.w800,
          color: p.textPrimary,
        ),
        contentTextStyle: TextStyle(
          fontSize: AppTamano.body,
          color: p.textSecondary,
        ),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.sheetBackground,
        surfaceTintColor: Colors.transparent,
      ),

      cardTheme: CardThemeData(
        color: p.cardBackground,
        surfaceTintColor: Colors.transparent,
      ),

      dividerTheme: DividerThemeData(color: p.divider, thickness: 1),

      listTileTheme: ListTileThemeData(
        textColor: p.textPrimary,
        iconColor: p.textSecondary,
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColores.primary
              : p.grey400,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColores.primary.withValues(alpha: 0.5)
              : p.grey200,
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.ink900,
        contentTextStyle: TextStyle(color: p.ink50),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
