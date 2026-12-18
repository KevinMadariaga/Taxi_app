// Matriz de responsividad de `RequestPreviewCard` — para cada tamaño de
// pantalla/inset físico simulado, verifica que no haya overflow de layout
// Y que "Aceptar" quede visible sin necesidad de scroll. Cubre: Android con
// barra de navegación de 3 botones, Android con gesture nav (inset físico
// en 0), iOS con home indicator, iOS con botón físico (sin inset), pantalla
// chica, pantalla grande/tablet y la más alta de las "normales" (Pro Max) —
// cruzado con presencia de comentario del cliente y de contraoferta, que
// son las dos variables que más cambian la altura real del panel de info.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/ui/driver_home/widgets/request_preview_card.dart';
import 'package:taxi_app/ui/driver_home/widgets/request_preview_map.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_sheet.dart';

import '../../../test_helpers/firebase_test_setup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await setupFirebaseForTests();
  });

  OpenTripRequest buildRequest({
    required bool comentario,
    required bool contraoferta,
    required bool destino,
  }) => OpenTripRequest(
    id: 'sol-1',
    clientId: 'cli-1',
    pickup: const Coordinates(10.5, -66.9),
    destination: destino ? const Coordinates(10.55, -66.95) : null,
    clientName: 'Juan Pérez',
    comment: comentario ? 'Por favor tocar la bocina al llegar' : null,
    pickupAddress: 'Av. Principal con calle 5, Caracas',
    fare: 5,
    myOffer: contraoferta ? 6 : null,
    paymentMethod: 'Efectivo',
    distanceKm: 1.2,
  );

  Future<void> pumpCard(
    WidgetTester tester, {
    required Size size,
    required double viewPaddingBottom,
    required double statusBarTop,
    required double paddingBottom,
    bool comentario = true,
    bool contraoferta = false,
    bool destino = false,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewPadding = FakeViewPadding(
      top: statusBarTop,
      bottom: viewPaddingBottom,
      left: 0,
      right: 0,
    );
    tester.view.padding = FakeViewPadding(
      top: statusBarTop,
      bottom: paddingBottom,
      left: 0,
      right: 0,
    );

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (context, child) => MaterialApp(
          home: RequestPreviewCard(
            request: buildRequest(
              comentario: comentario,
              contraoferta: contraoferta,
              destino: destino,
            ),
            driver: const Coordinates(10.51, -66.91),
            owesPenalty: true,
            onClose: () {},
            onAccept: () {},
            onCounterOffer: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  final escenarios =
      <
        String,
        ({
          Size size,
          double viewPaddingBottom,
          double statusBarTop,
          double paddingBottom,
        })
      >{
        // Android con barra de navegación física de 3 botones.
        'Android barra 3 botones (Pixel 6a)': (
          size: const Size(412, 892),
          viewPaddingBottom: 48,
          statusBarTop: 31,
          paddingBottom: 0, // Scaffold body ya está bajo el SafeArea ancestro
        ),
        // Android gesture nav completo: inset físico en 0.
        'Android gesture nav (inset 0)': (
          size: const Size(412, 892),
          viewPaddingBottom: 0,
          statusBarTop: 31,
          paddingBottom: 0,
        ),
        // iPhone con Face ID / home indicator (todos desde iPhone X).
        'iOS home indicator (iPhone 14)': (
          size: const Size(390, 844),
          viewPaddingBottom: 34,
          statusBarTop: 47,
          paddingBottom: 0,
        ),
        // iPhone con botón físico (SE) — sin inset inferior.
        'iOS botón físico (iPhone SE)': (
          size: const Size(375, 667),
          viewPaddingBottom: 0,
          statusBarTop: 20,
          paddingBottom: 0,
        ),
        // Pantalla chica real (Android gama baja).
        'Android chico (320x568)': (
          size: const Size(320, 568),
          viewPaddingBottom: 0,
          statusBarTop: 24,
          paddingBottom: 0,
        ),
        // Pantalla grande / tablet.
        'Tablet grande (800x1280)': (
          size: const Size(800, 1280),
          viewPaddingBottom: 0,
          statusBarTop: 24,
          paddingBottom: 0,
        ),
        // iPhone Pro Max, la más alta de las "normales".
        'iOS Pro Max (iPhone 15 Pro Max)': (
          size: const Size(430, 932),
          viewPaddingBottom: 34,
          statusBarTop: 59,
          paddingBottom: 0,
        ),
      };

  for (final entry in escenarios.entries) {
    for (final comentario in [false, true]) {
      for (final contraoferta in [false, true]) {
        final desc =
            '${entry.key} — comentario=$comentario contraoferta=$contraoferta';
        testWidgets(desc, (tester) async {
          await pumpCard(
            tester,
            size: entry.value.size,
            viewPaddingBottom: entry.value.viewPaddingBottom,
            statusBarTop: entry.value.statusBarTop,
            paddingBottom: entry.value.paddingBottom,
            comentario: comentario,
            contraoferta: contraoferta,
          );
          expect(tester.takeException(), isNull, reason: desc);

          // El botón "Aceptar" tiene que quedar completamente visible por
          // encima del inset físico (barra de navegación / home indicator)
          // — si `navBarGap` se queda corto, el botón termina tapado.
          final boton = find.widgetWithText(AppButton, 'Aceptar');
          expect(boton, findsOneWidget, reason: desc);
          final rect = tester.getRect(boton);
          final screenHeight = entry.value.size.height;
          final insetInferior = entry.value.viewPaddingBottom;
          expect(
            rect.bottom,
            lessThanOrEqualTo(screenHeight - insetInferior),
            reason: '$desc — "Aceptar" tapado por el inset físico',
          );
          expect(
            rect.top,
            greaterThanOrEqualTo(0),
            reason: '$desc — "Aceptar" fuera de pantalla por arriba',
          );

          // Regresión: con un split por flex (fijo o adaptado por
          // contenido), el aire sobrante de pantallas altas/tablets se
          // acumulaba DEBAJO de "Aceptar" además del `navBarGap`, dejando
          // un hueco grande entre el botón y el borde de la pantalla. 120px
          // cubre holgadamente el `navBarGap` más alto del set (barra de 3
          // botones de Android, escalado por ScreenUtil en pantallas
          // grandes) sin dejar pasar ese sobrante.
          final huecoInferior = screenHeight - insetInferior - rect.bottom;
          expect(
            huecoInferior,
            lessThan(120),
            reason:
                '$desc — hueco de ${huecoInferior.toStringAsFixed(1)}px '
                'entre "Aceptar" y el borde inferior, mucho más que el '
                'navBarGap esperado',
          );

          // El mapa sigue por debajo de las esquinas redondeadas: ni hueco
          // entre los dos ni mapa tapado de más.
          final mapaBottom = tester
              .getRect(find.byType(RequestPreviewMap))
              .bottom;
          final hojaTop = tester.getRect(find.byType(SheetSurface)).top;
          expect(
            mapaBottom - hojaTop,
            closeTo(RequestPreviewMap.sheetOverlap, 0.5),
            reason: desc,
          );
          expect(hojaTop, greaterThan(entry.value.size.height * 0.35));
        });
      }
    }
  }

  testWidgets('con destino, el split mapa/panel no cambia de alto', (
    tester,
  ) async {
    const size = Size(390, 844);
    const viewPaddingBottom = 34.0;
    const statusBarTop = 47.0;

    await pumpCard(
      tester,
      size: size,
      viewPaddingBottom: viewPaddingBottom,
      statusBarTop: statusBarTop,
      paddingBottom: 0,
    );
    final alturaSinDestino = tester
        .getRect(find.byType(RequestPreviewMap))
        .height;

    await pumpCard(
      tester,
      size: size,
      viewPaddingBottom: viewPaddingBottom,
      statusBarTop: statusBarTop,
      paddingBottom: 0,
      destino: true,
    );
    expect(tester.takeException(), isNull);
    final alturaConDestino = tester
        .getRect(find.byType(RequestPreviewMap))
        .height;

    expect(alturaConDestino, alturaSinDestino);
  });

  testWidgets('Ofertar y Aceptar miden igual; los tramos se alternan', (
    tester,
  ) async {
    await pumpCard(
      tester,
      size: const Size(320, 568),
      viewPaddingBottom: 0,
      statusBarTop: 24,
      paddingBottom: 0,
      destino: true,
    );
    expect(
      tester.getSize(find.widgetWithText(AppButton, 'Ofertar')),
      tester.getSize(find.widgetWithText(AppButton, 'Aceptar')),
    );

    Color? colorOf(String label) => tester
        .widget<Material>(
          find
              .ancestor(of: find.text(label), matching: find.byType(Material))
              .first,
        )
        .color;
    Finder button(String label) => find
        .ancestor(of: find.text(label), matching: find.byType(Material))
        .first;
    final pickup = tester.getRect(button('Recoger'));
    final trip = tester.getRect(button('Llevar'));
    expect(pickup.size, trip.size);
    expect(pickup.top, trip.top);
    expect(pickup.left, closeTo(320 - trip.right, 0.5));

    final active = colorOf('Recoger');
    expect(colorOf('Llevar'), isNot(active));
    await tester.tap(find.text('Llevar'));
    await tester.pump();
    expect(colorOf('Llevar'), active);
    expect(colorOf('Recoger'), isNot(active));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('sin destino solo se puede ver la recogida', (tester) async {
    await pumpCard(
      tester,
      size: const Size(390, 844),
      viewPaddingBottom: 0,
      statusBarTop: 24,
      paddingBottom: 0,
    );
    expect(find.text('Recoger'), findsOneWidget);
    expect(find.text('Llevar'), findsNothing);
  });

  testWidgets('con contraoferta, arriba va el valor al que se acepta', (
    tester,
  ) async {
    await pumpCard(
      tester,
      size: const Size(390, 844),
      viewPaddingBottom: 0,
      statusBarTop: 24,
      paddingBottom: 0,
      contraoferta: true,
    );
    // "Aceptar" toma el valor del cliente, no la contraoferta.
    expect(find.text('\$5'), findsOneWidget);
    expect(find.text('Tu oferta · \$6', findRichText: true), findsOneWidget);
  });

  test('la cámara pone el avance hacia arriba y deja ver los dos puntos', () {
    const size = Size(390, 400);
    const center = LatLng(10.5, -66.9);
    for (final to in const [
      LatLng(10.52, -66.9),
      LatLng(10.48, -66.88),
      LatLng(10.5, -66.93),
    ]) {
      final camera = RequestPreviewMap.cameraFor(
        [center, to],
        from: center,
        to: to,
        size: size,
      );
      Offset onScreen(LatLng p) {
        final o = ProyeccionMercator.pixelOffset(
          center: camera.target,
          point: p,
          zoom: camera.zoom,
        );
        final a = -camera.bearing * math.pi / 180;
        return Offset(
          o.dx * math.cos(a) - o.dy * math.sin(a),
          o.dx * math.sin(a) + o.dy * math.cos(a),
        );
      }

      final start = onScreen(center), end = onScreen(to);
      expect(end.dy, lessThan(start.dy));
      expect(end.dx, closeTo(start.dx, 2));
      expect(start.dy, lessThanOrEqualTo(size.height / 2 - 40));
      expect(end.dy, greaterThanOrEqualTo(-size.height / 2 + 40));
    }
  });
}
