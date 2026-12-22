import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/ui/account/widgets/account_header.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required bool photoPending,
    ThemeData? theme,
  }) => tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        theme: theme ?? AppThemeConfig.lightTheme,
        home: Scaffold(
          body: AccountHeader(
            isDriver: true,
            name: 'Ana Pérez',
            photoUrl: '',
            trips: 3,
            rating: 4.8,
            photoPending: photoPending,
          ),
        ),
      ),
    ),
  );

  testWidgets('foto nueva sin aprobar: "Pendiente de aprobación"', (
    tester,
  ) async {
    await pump(tester, photoPending: true);
    expect(find.text('Pendiente de aprobación'), findsOneWidget);

    await pump(tester, photoPending: true, theme: AppThemeConfig.darkTheme);
    expect(find.text('Pendiente de aprobación'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('foto aprobada: sin marca', (tester) async {
    await pump(tester, photoPending: false);
    expect(find.text('Pendiente de aprobación'), findsNothing);
  });
}
