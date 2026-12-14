import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:taxi_app/ui/location_search/view_models/location_search_view_model.dart';
import 'package:taxi_app/ui/location_search/widgets/location_search_screen.dart';

import '../../../../testing/fakes/fake_favorite_places_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_place_search_repository.dart';
import '../../../../testing/fakes/fake_recent_places_repository.dart';

const _here = Coordinates(8.2488, -73.3471);
const _ufps = Coordinates(8.2401, -73.3195);

/// Abre la pantalla desde un botón para poder leer lo que devuelve al
/// cerrarse.
const _pickupScreen = LocationSearchScreen(
  title: '¿Dónde te recogemos?',
  mapTitle: 'Elige el punto de recogida',
  showCurrentLocation: true,
);

Widget _app(
  ThemeData Function() theme,
  void Function(PlacePick?) onResult, {
  LocationSearchScreen screen = _pickupScreen,
  FakeRecentPlacesRepository? recent,
  FakePlaceSearchRepository? search,
}) {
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
        value:
            recent ??
            FakeRecentPlacesRepository(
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
        value:
            search ??
            FakePlaceSearchRepository(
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
                  await Navigator.of(
                    context,
                  ).push<PlacePick>(MaterialPageRoute(builder: (_) => screen)),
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
    // Título despegado de la barra de estado.
    expect(appBar.toolbarHeight, greaterThan(kToolbarHeight));
  });

  testWidgets('buscar y tocar un resultado lo devuelve como recogida', (
    tester,
  ) async {
    PlacePick? result;
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, (r) => result = r),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'ufps');
    await tester.pump(LocationSearchViewModel.searchDebounce);
    await tester.pumpAndSettle();
    expect(find.text('Casa'), findsNothing, reason: 'oculta las secciones');
    await tester.tap(find.text('UFPS Ocaña'));
    await tester.pumpAndSettle();

    expect(result?.position, _ufps);
    expect(result?.name, 'UFPS Ocaña');
    expect(result?.isCurrentLocation, isFalse);
  });

  testWidgets('"Ubicación actual" vuelve al GPS', (tester) async {
    PlacePick? result;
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

  testWidgets('modo destino: sin "Ubicación actual", sigue abierta y guarda '
      'el destino en recientes', (tester) async {
    final recent = FakeRecentPlacesRepository(
      places: [
        const RecentPlace(
          name: 'Hospital Emiro Quintero',
          address: 'Calle 7',
          position: _ufps,
        ),
      ],
    );
    final picks = <PlacePick>[];
    await tester.pumpWidget(
      _app(
        () => AppThemeConfig.lightTheme,
        (_) {},
        recent: recent,
        screen: LocationSearchScreen(
          title: '¿A dónde vamos?',
          searchHint: 'Tu destino',
          mapTitle: 'Elige tu destino en el mapa',
          rememberPicks: true,
          destinationLayout: true,
          onPicked: (_, pick) async => picks.add(pick),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Ubicación actual'), findsNothing);
    expect(find.text('Tu destino'), findsOneWidget);
    expect(find.text('Elegir en el mapa'), findsOneWidget);
    expect(find.text('Favoritos'), findsOneWidget);
    expect(find.text('Pegar ubicación'), findsOneWidget);
    // Historial bajo su título, en una línea: la dirección.
    expect(find.text('Recientes'), findsOneWidget);
    expect(find.text('Calle 7'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Recientes')).dy,
      greaterThan(tester.getBottomLeft(find.text('Pegar ubicación')).dy),
    );

    // Favoritos abre la hoja; elegir uno sigue a confirmar.
    await tester.tap(find.text('Favoritos'));
    await tester.pumpAndSettle();
    expect(find.text('Favoritos guardados'), findsOneWidget);
    await tester.tap(find.text('Casa'));
    await tester.pumpAndSettle();
    expect(picks.single.name, 'Casa');
    expect(find.text('¿A dónde vamos?'), findsOneWidget);
    expect(recent.places.first.name, 'Casa');
  });

  testWidgets('pegar sin nada copiado o sin coordenadas avisa', (tester) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? (clipboard == null ? null : {'text': clipboard})
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(_app(() => AppThemeConfig.lightTheme, (_) {}));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pegar ubicación'));
    await tester.pumpAndSettle();
    expect(
      find.text('Copia primero la ubicación o el link de Google Maps.'),
      findsOneWidget,
    );

    ScaffoldMessenger.of(
      tester.element(find.text('Pegar ubicación')),
    ).removeCurrentSnackBar();
    clipboard = 'hola, nos vemos en el parque';
    await tester.tap(find.text('Pegar ubicación'));
    await tester.pumpAndSettle();
    expect(
      find.text('No encontramos una ubicación en lo que copiaste.'),
      findsOneWidget,
    );
  });

  for (final (name, theme) in [
    ('claro', () => AppThemeConfig.lightTheme),
    ('oscuro', () => AppThemeConfig.darkTheme),
  ]) {
    for (final size in [const Size(320, 568), const Size(800, 1280)]) {
      testWidgets(
        'destino $name ${size.width.toInt()}px: sin desbordes y quita '
        'favoritos',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            _app(
              theme,
              (_) {},
              screen: const LocationSearchScreen(
                title: '¿A dónde vamos?',
                searchHint: 'Tu destino',
                mapTitle: 'Elige tu destino en el mapa',
                destinationLayout: true,
              ),
            ),
          );
          await tester.tap(find.text('abrir'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          await tester.tap(find.text('Favoritos'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Eliminar favorito'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Eliminar'));
          await tester.pumpAndSettle();
          expect(
            find.text('No tienes favoritos guardados todavía.'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
