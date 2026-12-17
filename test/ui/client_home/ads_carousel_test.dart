import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/ads/ads_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/ui/client_home/widgets/ad_detail.dart';
import 'package:taxi_app/ui/client_home/widgets/ads_carousel.dart';

import '../../../testing/fakes/fake_ads_repository.dart';
import '../../../testing/fakes/fake_external_apps_repository.dart';

final _full = Ad(
  id: 'a1',
  imageUrl: 'https://x/a.jpg',
  createdAt: DateTime(2026),
  title: 'Panadería La Espiga',
  detail: 'Pan caliente todo el día. Domicilios en Ocaña.',
  whatsapp: '3001234567',
  instagram: '@laespiga',
);

Widget _app(Widget home, {List<Ad> ads = const []}) => MultiProvider(
  providers: [
    Provider<AdsRepository>.value(value: FakeAdsRepository(ads: ads)),
    Provider<ExternalAppsRepository>.value(value: FakeExternalAppsRepository()),
  ],
  child: ScreenUtilInit(
    designSize: const Size(390, 844),
    builder: (_, _) =>
        MaterialApp(theme: AppThemeConfig.lightTheme, home: home),
  ),
);

void main() {
  testWidgets('el carrusel pasa solo cada 10 s y omite los vencidos', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        ads: [
          Ad(id: 'a', imageUrl: 'https://x/a.jpg', createdAt: DateTime.now()),
          Ad(
            id: 'vencido',
            imageUrl: 'https://x/v.jpg',
            createdAt: DateTime.now(),
            expiresAt: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ],
        const Scaffold(
          body: SizedBox(
            height: 200,
            child: AdsCarousel(lastCard: Text('promociona')),
          ),
        ),
      ),
    );
    await tester.pump();
    // Primero el anuncio; "¿Quieres promocionar?" va al final.
    expect(find.text('promociona'), findsNothing);
    // 2 páginas (1 anuncio vigente + promociona) → 2 puntos.
    expect(find.byType(AnimatedContainer), findsNWidgets(2));

    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('promociona'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('promociona'), findsNothing, reason: 'vuelve al inicio');
  });

  testWidgets('sin anuncios ni tarjeta final el carrusel no ocupa espacio', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const Scaffold(body: Column(children: [AdsCarousel(height: 180)]))),
    );
    await tester.pump();
    expect(tester.getSize(find.byType(AdsCarousel)).height, 0);
  });

  testWidgets('detalle con WhatsApp e Instagram a 320 px; abre WhatsApp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Uri? opened;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: AdDetail(
            ad: _full,
            open: (link) async {
              opened = link;
              return true;
            },
          ),
        ),
      ),
    );
    expect(find.text('Ver en Instagram'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Escribir por WhatsApp'));
    await tester.pump();
    expect(opened?.host, 'wa.me');
    expect(opened?.queryParameters['text'], 'Hola, vi su anuncio en Ride.');
  });

  testWidgets('sin enlaces válidos no muestra botones de contacto', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: AdDetail(
            ad: Ad(
              id: 'b',
              imageUrl: 'https://x/b.jpg',
              createdAt: DateTime(2026),
              title: 'Solo título',
              whatsapp: '12',
            ),
            open: (_) async => true,
          ),
        ),
      ),
    );
    expect(find.text('Solo título'), findsOneWidget);
    expect(find.text('Escribir por WhatsApp'), findsNothing);
  });
}
