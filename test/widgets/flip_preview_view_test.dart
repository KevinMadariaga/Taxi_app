import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/widgets/flip_preview_view.dart';

void main() {
  late File photo;

  setUpAll(() {
    photo = File('${Directory.systemTemp.createTempSync().path}/foto.jpg')
      ..writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xD9]);
  });

  for (final size in [const Size(360, 640), const Size(800, 1200)]) {
    testWidgets(
      '${size.width.toInt()}px: sin overflow; Continuar sin voltear devuelve '
      'la misma foto',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        File? result;
        await tester.pumpWidget(
          ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (_, _) => MaterialApp(
              theme: AppThemeConfig.lightTheme,
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () async =>
                      result = await showFlipPreview(context, imageFile: photo),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();

        expect(find.text('Revisa tu foto'), findsOneWidget);

        // Voltear dos veces vuelve al original: no hace falta reescribir.
        await tester.tap(find.text('Voltear'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Voltear'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        expect(result?.path, photo.path);
      },
    );
  }
}
