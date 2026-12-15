import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/map_button_colors.dart';

/// Contraste WCAG entre dos colores opacos.
double contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  // Terreno y autopista del mapa oscuro (`MapStyle`).
  const darkMap = [Color(0xFF1D2129), Color(0xFF3A4150)];

  for (final dark in [false, true]) {
    testWidgets('los botones se distinguen, oscuro: $dark', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            theme: dark ? AppThemeConfig.darkTheme : AppThemeConfig.lightTheme,
            home: Builder(
              builder: (c) {
                ctx = c;
                return Column(
                  children: [
                    AppButton(
                      label: 'Ofertar',
                      secondary: true,
                      onPressed: () {},
                    ),
                    AppButton(label: 'Aceptar', onPressed: () {}),
                  ],
                );
              },
            ),
          ),
        ),
      );
      final map = mapButtonColors(ctx);
      expect(contrast(map.foreground, map.background), greaterThan(4.5));

      final style = tester
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .style!;
      final background = style.backgroundColor!.resolve({})!;
      final text = style.foregroundColor!.resolve({})!;
      expect(contrast(text, background), greaterThan(4.5));

      final primary = tester
          .widget<ElevatedButton>(find.byType(ElevatedButton))
          .style!;
      final fill = primary.backgroundColor!.resolve({})!;
      expect(
        contrast(primary.foregroundColor!.resolve({})!, fill),
        greaterThan(4.5),
      );
      // En oscuro lo distingue el borde, no el relleno.
      expect(
        contrast(primary.side!.resolve({})!.color, ctx.palette.surface),
        greaterThan(3),
      );

      if (dark) {
        for (final ground in darkMap) {
          expect(contrast(map.background, ground), greaterThan(3));
        }
        final border = style.side!.resolve({})!.color;
        expect(contrast(border, ctx.palette.surface), greaterThan(3));
      }
    });
  }
}
