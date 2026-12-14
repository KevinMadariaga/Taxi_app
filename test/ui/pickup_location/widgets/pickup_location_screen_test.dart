import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/place_search/place_search_repository.dart';
import 'package:taxi_app/data/repositories/recent_places/recent_places_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/ui/pickup_location/view_models/pickup_location_view_model.dart';
import 'package:taxi_app/ui/pickup_location/widgets/pickup_location_screen.dart';

import '../../../../testing/fakes/fake_favorite_places_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_place_search_repository.dart';
import '../../../../testing/fakes/fake_recent_places_repository.dart';

const _here = Coordinates(8.2488, -73.3471);
const _ufps = Coordinates(8.2401, -73.3195);

/// Abre la pantalla desde un botón para poder leer lo que devuelve al
/// cerrarse.
Widget _app(
  ThemeData Function() theme,
  void Function(PickupSelection?) onResult,
) {
  return MultiProvider(
    providers: [
      Provider<LocationRepository>.value(
        value: FakeLocationRepository(lastKnown: _here, address: 'Calle 11'),
      ),
      Provider<FavoritePlacesRepository>.value(
        value: FakeFavoritePlacesRepository(
          places: [
            const FavoritePlace(
              id: 'f1',
              name: 'Casa',
              address: 'Cra 7',
              position: _here,
            ),
          ],
        ),
      ),
      Provider<RecentPlacesRepository>.value(
        value: FakeRecentPlacesRepository(
          places: [
            const RecentPlace(
              name: 'Hospital Emiro Quintero',
              address: 'Calle 7',
              position: _ufps,
            ),
          ],
        ),
      ),
      Provider<PlaceSearchRepository>.value(
        value: FakePlaceSearchRepository(
          places: [
            const PlaceSuggestion(
              name: 'UFPS Ocaña',
              address: 'Vía Acolsure',
              placeId: 'p1',
            ),
          ],
          resolved: _ufps,
        ),
      ),
    ],
    child: ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        theme: theme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => onResult(
                  await Navigator.of(context).push<PickupSelection>(
                    MaterialPageRoute(
                      builder: (_) => const PickupLocationScreen(),
                    ),
                  ),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  for (final (name, theme) in [
    ('claro', () => AppThemeConfig.lightTheme),
    ('oscuro', () => AppThemeConfig.darkTheme),
  ]) {
    for (final size in [const Size(360, 640), const Size(800, 1280)]) {
      testWidgets(
        'modo $name ${size.width.toInt()}px: secciones sin desbordes',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(_app(theme, (_) {}));
          await tester.tap(find.text('abrir'));
          await tester.pumpAndSettle();

          expect(find.text('¿Dónde te recogemos?'), findsOneWidget);
          expect(find.text('Buscar ubicación'), findsOneWidget);
          expect(find.text('Casa'), findsOneWidget);
          expect(find.text('Agregar favorito'), findsOneWidget);
          expect(find.text('Ubicación actual'), findsOneWidget);
          expect(find.text('Hospital Emiro Quintero'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text('Elegir en el mapa'),
            100,
            scrollable: find.descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            ),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('la barra de estado no sale en el amarillo de marca', (
    tester,
  ) async {
    await tester.pumpWidget(_app(() => AppThemeConfig.lightTheme, (_) {}));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    final style = appBar.systemOverlayStyle;
    expect(style, isNotNull);
    expect(style!.statusBarColor, isNot(AppColores.primary));
    expect(appBar.backgroundColor, isNot(AppColores.primary));
    expect(style.statusBarIconBrightness, Brightness.dark);
  });

  testWidgets('buscar y tocar un resultado lo devuelve como recogida', (
    tester,
  ) async {
    PickupSelection? result;
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, (r) => result = r),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'ufps');
    await tester.pump(PickupLocationViewModel.searchDebounce);
    await tester.pumpAndSettle();
    expect(find.text('Casa'), findsNothing, reason: 'oculta las secciones');
    await tester.tap(find.text('UFPS Ocaña'));
    await tester.pumpAndSettle();

    expect(result?.position, _ufps);
    expect(result?.name, 'UFPS Ocaña');
    expect(result?.isCurrentLocation, isFalse);
  });

  testWidgets('"Ubicación actual" vuelve al GPS', (tester) async {
    PickupSelection? result;
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, (r) => result = r),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Calle 11'), findsOneWidget);
    await tester.tap(find.text('Ubicación actual'));
    await tester.pumpAndSettle();
    expect(result?.isCurrentLocation, isTrue);
    expect(result?.position, _here);
  });
}
