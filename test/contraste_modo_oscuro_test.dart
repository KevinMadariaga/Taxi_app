import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Contraste WCAG 2.x entre dos colores opacos.
double contraste(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (claro, oscuro) = la > lb ? (la, lb) : (lb, la);
  return (claro + 0.05) / (oscuro + 0.05);
}

/// AA para texto normal. Los íconos (3:1) quedan cubiertos con margen.
const aa = 4.5;

void main() {
  const oscuro = AppPalette.dark;

  test('colores de estado legibles sobre las superficies oscuras', () {
    final tokens = {
      'successText': oscuro.successText,
      'errorText': oscuro.errorText,
      'dangerText': oscuro.dangerText,
      'infoText': oscuro.infoText,
    };
    for (final fondo in [oscuro.cardBackground, oscuro.surface]) {
      tokens.forEach((nombre, color) {
        expect(
          contraste(color, fondo),
          greaterThanOrEqualTo(aa),
          reason: '$nombre sobre $fondo',
        );
      });
    }
  });

  test('chip de marca legible en ambos temas', () {
    for (final p in [AppPalette.light, oscuro]) {
      expect(
        contraste(p.brandChipText, p.brandChipBackground),
        greaterThanOrEqualTo(aa),
      );
    }
  });

  test('modo claro no cambia: los tokens nuevos son los de AppColores', () {
    const claro = AppPalette.light;
    expect(claro.successText, AppColores.success);
    expect(claro.errorText, AppColores.error);
    expect(claro.dangerText, AppColores.danger);
    expect(claro.infoText, AppColores.secondary);
    expect(claro.brandChipBackground, AppColores.brand50);
    expect(claro.brandChipText, AppColores.brand900);
  });

  test('sobre el ámbar el contenido es oscuro; sobre brand700, blanco', () {
    for (final ambar in [AppColores.primary, AppColores.brand400]) {
      expect(contraste(AppColores.ink900, ambar), greaterThanOrEqualTo(aa));
      // Por qué no blanco: queda muy por debajo.
      expect(contraste(Colors.white, ambar), lessThan(3));
    }
    expect(
      contraste(Colors.white, AppColores.brand700),
      greaterThanOrEqualTo(aa),
    );
  });

  group('AppButton principal: color del texto', () {
    Future<Color?> colorTexto(
      WidgetTester tester, {
      required AppPalette palette,
      VoidCallback? onPressed,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            brightness: palette == oscuro ? Brightness.dark : Brightness.light,
            extensions: [palette],
          ),
          home: Scaffold(
            body: AppButton(label: 'Ya llegué', onPressed: onPressed),
          ),
        ),
      );
      // MaterialApp anima el cambio de tema entre llamadas: esperar al final.
      await tester.pumpAndSettle();
      return tester
          .widget<RichText>(
            find.descendant(
              of: find.text('Ya llegué'),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style
          ?.color;
    }

    testWidgets('deshabilitado se lee, no blanco sobre gris', (tester) async {
      for (final p in [AppPalette.light, oscuro]) {
        final color = await colorTexto(tester, palette: p);
        expect(contraste(color!, p.ink200), greaterThanOrEqualTo(3));
      }
    });

    testWidgets('habilitado, blanco sobre el color principal', (tester) async {
      expect(
        await colorTexto(tester, palette: oscuro, onPressed: () {}),
        AppColores.textWhite,
      );
    });
  });

  group('flecha "atrás" de la AppBar se adapta a cada tema', () {
    Future<Color?> colorFlecha(
      WidgetTester tester,
      ThemeData Function() tema,
      PreferredSizeWidget Function(BuildContext) appBar,
    ) async {
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            theme: tema(),
            home: Builder(
              builder: (context) => Scaffold(appBar: appBar(context)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester
          .widget<RichText>(
            find.descendant(
              of: find.byIcon(Icons.arrow_back_rounded),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style
          ?.color;
    }

    const flecha = Icon(Icons.arrow_back_rounded);

    for (final (nombre, tema, palette) in [
      ('claro', () => AppThemeConfig.lightTheme, AppPalette.light),
      ('oscuro', () => AppThemeConfig.darkTheme, AppPalette.dark),
    ]) {
      testWidgets('appBarNeutra en $nombre: flecha legible sobre el fondo', (
        tester,
      ) async {
        final color = await colorFlecha(
          tester,
          tema,
          (context) => appBarNeutra(
            context,
            titulo: 'Detalle',
            leading: IconButton(onPressed: () {}, icon: flecha),
          ),
        );
        expect(color, palette.textPrimary);
        expect(contraste(color!, palette.background), greaterThanOrEqualTo(aa));
      });
    }

    testWidgets('AppBar de marca (ámbar) lleva la flecha oscura', (
      tester,
    ) async {
      final color = await colorFlecha(
        tester,
        () => AppThemeConfig.lightTheme,
        (_) => AppBar(
          leading: IconButton(onPressed: () {}, icon: flecha),
        ),
      );
      expect(color, AppColores.ink900);
      expect(contraste(color!, AppColores.primary), greaterThanOrEqualTo(aa));
    });
  });

  test('colorContenidoSobre: oscuro sobre ámbar y grises claros', () {
    expect(colorContenidoSobre(AppColores.primary), AppColores.ink900);
    expect(colorContenidoSobre(AppPalette.light.grey400), AppColores.ink900);
    for (final fondo in [
      AppColores.success,
      AppColores.error,
      AppColores.brand700,
      AppPalette.dark.grey400,
    ]) {
      final c = colorContenidoSobre(fondo);
      expect(c, AppColores.textWhite, reason: '$fondo');
      expect(contraste(c, fondo), greaterThanOrEqualTo(aa));
    }
  });

  group('defaults del tema sobre el ámbar', () {
    for (final (nombre, tema, palette) in [
      ('claro', () => AppThemeConfig.lightTheme, AppPalette.light),
      ('oscuro', () => AppThemeConfig.darkTheme, AppPalette.dark),
    ]) {
      testWidgets(
        '$nombre: botón principal blanco sobre negro, onPrimary oscuro',
        (tester) async {
          late ThemeData t;
          await tester.pumpWidget(
            ScreenUtilInit(
              designSize: const Size(390, 844),
              builder: (_, _) {
                t = tema();
                return const SizedBox();
              },
            ),
          );
          final fg = t.elevatedButtonTheme.style!.foregroundColor!.resolve({});
          expect(fg, Colors.white);
          final bg = t.elevatedButtonTheme.style!.backgroundColor!.resolve({})!;
          expect(contraste(fg!, bg), greaterThanOrEqualTo(aa));
          expect(t.colorScheme.onPrimary, AppColores.ink900);
          expect(t.appBarTheme.foregroundColor, AppColores.ink900);
          expect(t.textTheme.labelLarge!.color, palette.textPrimary);
        },
      );
    }
  });

  testWidgets('acentoMarca: ámbar legible como ícono/texto en ambos temas', (
    tester,
  ) async {
    for (final (tema, palette) in [
      (ThemeData(brightness: Brightness.light), AppPalette.light),
      (ThemeData(brightness: Brightness.dark), AppPalette.dark),
    ]) {
      late Color acento;
      await tester.pumpWidget(
        MaterialApp(
          theme: tema,
          home: Builder(
            builder: (context) {
              acento = acentoMarca(context);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Sobre la superficie (ítem seleccionado de la barra inferior, chips).
      expect(contraste(acento, palette.surface), greaterThanOrEqualTo(aa));
      // Ámbar puro sobre la superficie clara: por qué no se usa directo.
      if (tema.brightness == Brightness.light) {
        expect(contraste(AppColores.primary, palette.surface), lessThan(3));
      }
    }
  });
}
