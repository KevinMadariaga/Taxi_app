import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Medidas que escalan con la pantalla. Son getters, no campos: un campo se
/// calcula una sola vez, y si eso pasaba en el primer arranque antes de que
/// `ScreenUtil` conociera la pantalla real, textos e íconos quedaban grandes
/// hasta reiniciar la app.
///
/// Letra e íconos usan `.r` (la escala menor entre ancho y alto), no `.sp`:
/// en esta versión de `flutter_screenutil` `.sp` sigue solo al ancho, y en
/// una tablet el tema salía tres veces más grande.
class AppTamano {
  // Padding & margins
  static double get paddingXS => 8.w;
  static double get paddingSM => 12.w;
  static double get paddingMD => 16.w;
  static double get paddingLG => 24.w;

  // Border radius
  static double get radiusSM => 8.r;
  static double get radiusMD => 12.r;
  static double get radiusLG => 20.r;

  // Heights
  static double get buttonHeight => 48.h;
  static double get inputHeight => 50.h;
  static double get bottomSheetHeight => 0.35.sh;

  // Icon sizes
  static double get iconSM => 18.r;
  static double get iconMD => 24.r;
  static double get iconLG => 32.r;

  // Font sizes
  static double get title => 20.r;
  static double get subtitle => 16.r;
  static double get body => 14.r;
  static double get caption => 12.r;
}
